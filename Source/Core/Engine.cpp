// gcpkg C++20 Microkernel Runtime.
//
// Strictly 7 irreducible OS/VM primitive groups (seL4 minimality):
//   1. Sandboxed Lua 5.4 VM, sealed _ENV chunk loader, generic multi-VM scheduler
//   2. Native shared-library loader (RTLD_NOW|RTLD_LOCAL / LoadLibrary) + append-only ABI
//   3. Filesystem + OS advisory file locks (flock / LockFileEx)
//   4. Generic argv process & non-blocking byte-stream pipes + process groups
//   5. Time & atomic SIGINT/SIGTERM signal state
//   6. Raw host bootstrap facts (uname, path_sep, nproc, exe, cwd)
//   7. Pure data codecs (YAML/JSON) & zero-dependency SHA-256
//
// ZERO business libraries or concepts (NO libcurl, NO libarchive, NO OpenSSL,
// NO compiler interceptor, NO PTY, NO OS/Arch ABI tables).
#include <lua.hpp>
#include <yaml-cpp/yaml.h>

#include <algorithm>
#include <atomic>
#include <cctype>
#include <cerrno>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <limits>
#include <map>
#include <mutex>
#include <shared_mutex>
#include <string>
#include <thread>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#if defined(_WIN32)
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <io.h>
#include <sys/stat.h>
#include <windows.h>
#else
#include <dlfcn.h>
#include <fcntl.h>
#include <poll.h>
#include <sys/stat.h>
#include <sys/utsname.h>
#include <unistd.h>
#if defined(__APPLE__)
#include <mach-o/dyld.h>
#elif defined(__FreeBSD__)
#include <sys/sysctl.h>
#endif
#endif

#include "FastJson.h"
#include "PluginABI.h"
#include "Process.h"
#include "Scheduler.h"
#include "Sha256.h"

namespace fs = std::filesystem;

namespace gcpkg {

namespace {

char kEnvKey = 0;
char kLoadedKey = 0;
std::mutex g_logMutex;
bool g_ttyTraceLineActive = false;

#if defined(_WIN32)
std::wstring utf8ToWide(const char* s);
#endif
fs::path fsPathFromUtf8(const std::string& s);
std::FILE* openUtf8File(const char* path, const char* mode);
bool readAllUtf8File(const char* path, std::string& out);

// ---------------------------------------------------------------- process-wide sound file caches ---
// 1. Stat-validated SHA-256 cache (keyed by path; always re-verifies size + mtime + inode via ::stat).
// 2. Immutable committed `<store>/pkg/<key>/share/gcpkg/*` text cache (per §8.11 Contract 1; invalidated
//    immediately on any in-process write/append/rm/rename/copy touching that path or prefix).
struct Sha256StatEntry {
    int64_t size = -1;
    int64_t mtimeSec = 0;
    int64_t mtimeNsec = 0;
    uint64_t ino = 0;
    std::string hex;
};
std::shared_mutex g_sha256CacheMu;
std::unordered_map<std::string, Sha256StatEntry> g_sha256Cache;

std::shared_mutex g_immutableTextMu;
std::unordered_map<std::string, std::string> g_immutableTextCache;

// 3. Formal-mode immutable host filesystem read caches (enabled ONLY after `lockFormalNoExecMode()`
//    is irreversibly latched with Seccomp-BPF / Windows JobObject, when the host FS is 100% read-only).
std::shared_mutex g_formalTextMu;
std::unordered_map<std::string, std::pair<bool, std::string>> g_formalTextCache;

std::shared_mutex g_formalTypeMu;
// 0 = missing, 1 = regular file, 2 = directory, 3 = other existing
std::unordered_map<std::string, std::uint8_t> g_formalTypeCache;

std::shared_mutex g_formalListdirMu;
std::unordered_map<std::string, std::vector<std::string>> g_formalListdirCache;

std::shared_mutex g_formalRealpathMu;
std::unordered_map<std::string, std::string> g_formalRealpathCache;

std::uint8_t formalCachedPathType(const std::string& path) {
    {
        std::shared_lock<std::shared_mutex> lk(g_formalTypeMu);
        auto it = g_formalTypeCache.find(path);
        if (it != g_formalTypeCache.end()) return it->second;
    }
    std::error_code ec;
    fs::file_status st = fs::status(fsPathFromUtf8(path), ec);
    std::uint8_t kind = 0;
    if (!ec && fs::exists(st)) {
        if (fs::is_regular_file(st)) kind = 1;
        else if (fs::is_directory(st)) kind = 2;
        else kind = 3;
    }
    {
        std::unique_lock<std::shared_mutex> lk(g_formalTypeMu);
        if (g_formalTypeCache.size() > 65536) g_formalTypeCache.clear();
        g_formalTypeCache[path] = kind;
    }
    return kind;
}

bool isImmutablePkgSharePath(const std::string& p) {
    if (p.empty()) return false;
    return p.find("/pkg/") != std::string::npos &&
           p.find("/share/gcpkg/") != std::string::npos &&
           p.find("/.stage-") == std::string::npos &&
           p.find("/.old-") == std::string::npos;
}

void invalidateFileCachesFor(const std::string& rawPath, bool isTreeMutation) {
    if (rawPath.empty()) return;
    std::string norm = rawPath;
    for (char& c : norm) if (c == '\\') c = '/';
    while (norm.size() > 1 && norm.back() == '/') norm.pop_back();
    auto matches = [&](const std::string& k) -> bool {
        if (k == norm) return true;
        if (!isTreeMutation) return false;
        return k.size() > norm.size() && k.compare(0, norm.size(), norm) == 0 && k[norm.size()] == '/';
    };
    {
        std::unique_lock<std::shared_mutex> lk(g_sha256CacheMu);
        if (!g_sha256Cache.empty()) {
            if (!isTreeMutation) {
                g_sha256Cache.erase(norm);
                if (rawPath != norm) g_sha256Cache.erase(rawPath);
            } else {
                for (auto it = g_sha256Cache.begin(); it != g_sha256Cache.end(); ) {
                    if (matches(it->first)) it = g_sha256Cache.erase(it);
                    else ++it;
                }
            }
        }
    }
    if (isTreeMutation || isImmutablePkgSharePath(norm)) {
        std::unique_lock<std::shared_mutex> lk(g_immutableTextMu);
        if (!g_immutableTextCache.empty()) {
            if (!isTreeMutation) {
                g_immutableTextCache.erase(norm);
                if (rawPath != norm) g_immutableTextCache.erase(rawPath);
            } else {
                for (auto it = g_immutableTextCache.begin(); it != g_immutableTextCache.end(); ) {
                    if (matches(it->first)) it = g_immutableTextCache.erase(it);
                    else ++it;
                }
            }
        }
    }
}

bool readFileMaybeImmutableCached(const std::string& path, std::string& out) {
    if (isFormalNoExecMode()) {
        {
            std::shared_lock<std::shared_mutex> lk(g_formalTextMu);
            auto it = g_formalTextCache.find(path);
            if (it != g_formalTextCache.end()) {
                if (!it->second.first) return false;
                out = it->second.second;
                return true;
            }
        }
        bool ok = readAllUtf8File(path.c_str(), out);
        if (!ok || out.size() <= 2u * 1024u * 1024u) {
            std::unique_lock<std::shared_mutex> lk(g_formalTextMu);
            if (g_formalTextCache.size() > 16384) g_formalTextCache.clear();
            g_formalTextCache[path] = {ok, ok ? out : std::string()};
        }
        return ok;
    }
    if (isImmutablePkgSharePath(path)) {
        {
            std::shared_lock<std::shared_mutex> lk(g_immutableTextMu);
            auto it = g_immutableTextCache.find(path);
            if (it != g_immutableTextCache.end()) {
                out = it->second;
                return true;
            }
        }
        if (!readAllUtf8File(path.c_str(), out)) return false;
        if (out.size() <= 2u * 1024u * 1024u) {
            std::unique_lock<std::shared_mutex> lk(g_immutableTextMu);
            if (g_immutableTextCache.size() > 4096) g_immutableTextCache.clear();
            g_immutableTextCache[path] = out;
        }
        return true;
    }
    return readAllUtf8File(path.c_str(), out);
}

bool cachedSha256File(const std::string& path, std::string& outHex) {
#if defined(_WIN32)
    struct _stat64 st {};
    std::wstring wp = utf8ToWide(path.c_str());
    int rc = wp.empty() ? ::_stat64(path.c_str(), &st) : ::_wstat64(wp.c_str(), &st);
    if (rc == 0 && (st.st_mode & _S_IFREG)) {
        int64_t sz = static_cast<int64_t>(st.st_size);
        int64_t mt = static_cast<int64_t>(st.st_mtime);
        {
            std::shared_lock<std::shared_mutex> lk(g_sha256CacheMu);
            auto it = g_sha256Cache.find(path);
            if (it != g_sha256Cache.end() && it->second.size == sz && it->second.mtimeSec == mt) {
                outHex = it->second.hex;
                return true;
            }
        }
        if (!Sha256::hashFile(path, outHex)) return false;
        std::unique_lock<std::shared_mutex> lk(g_sha256CacheMu);
        if (g_sha256Cache.size() > 16384) g_sha256Cache.clear();
        g_sha256Cache[path] = Sha256StatEntry{sz, mt, 0, 0, outHex};
        return true;
    }
    return Sha256::hashFile(path, outHex);
#else
    struct stat st {};
    if (::stat(path.c_str(), &st) == 0 && S_ISREG(st.st_mode)) {
        int64_t sz = static_cast<int64_t>(st.st_size);
        int64_t mtSec = static_cast<int64_t>(st.st_mtime);
#if defined(__APPLE__)
        int64_t mtNsec = static_cast<int64_t>(st.st_mtimespec.tv_nsec);
#else
        int64_t mtNsec = static_cast<int64_t>(st.st_mtim.tv_nsec);
#endif
        uint64_t ino = static_cast<uint64_t>(st.st_ino);
        {
            std::shared_lock<std::shared_mutex> lk(g_sha256CacheMu);
            auto it = g_sha256Cache.find(path);
            if (it != g_sha256Cache.end() &&
                it->second.size == sz &&
                it->second.mtimeSec == mtSec &&
                it->second.mtimeNsec == mtNsec &&
                it->second.ino == ino) {
                outHex = it->second.hex;
                return true;
            }
        }
        if (!Sha256::hashFile(path, outHex)) return false;
        std::unique_lock<std::shared_mutex> lk(g_sha256CacheMu);
        if (g_sha256Cache.size() > 16384) g_sha256Cache.clear();
        g_sha256Cache[path] = Sha256StatEntry{sz, mtSec, mtNsec, ino, outHex};
        return true;
    }
    return Sha256::hashFile(path, outHex);
#endif
}

// ---------------------------------------------------------------- real-time CPU & live trace ---
struct CpuSample {
    double wallSec = 0.0;
    double selfCpuSec = 0.0;
    double childCpuSec = 0.0;
    int liveChildren = 0;
    double rssMb = 0.0;
};

struct CpuUsageSnapshot {
    double treeCpuPct = 0.0;
    double selfCpuPct = 0.0;
    double childCpuPct = 0.0;
    int liveChildren = 0;
    double rssMb = 0.0;
    int64_t uptimeMs = 0;
};

struct ActiveTraceSlot {
    std::string node;
    std::string phase;
    std::string detail;
    int64_t startedMs = 0;
    int64_t phaseStartedMs = 0;
};

struct TraceState {
    std::mutex mu;
    std::condition_variable cv;
    bool enabled = false;
    bool verbosePhases = false;
    bool monitorRunning = false;
    int intervalMs = 1000;
    int64_t startMs = 0;
    int doneCount = 0;
    int totalCount = 0;
    int lowCpuStreak = 0;
    std::string jsonlPath;
    std::map<std::string, ActiveTraceSlot> slots;
    std::unordered_map<std::thread::id, std::string> threadSlot;
    CpuSample lastCpu;
    bool hasLastCpu = false;
    std::thread monitorThread;
};

TraceState g_trace;

int64_t steadyNowMs() {
    using namespace std::chrono;
    return duration_cast<milliseconds>(steady_clock::now().time_since_epoch()).count();
}

double steadyNowSec() {
    using namespace std::chrono;
    return duration<double>(steady_clock::now().time_since_epoch()).count();
}

#if !defined(_WIN32) && (defined(__linux__) || defined(__ANDROID__))
bool parseProcStatLine(const std::string& line, int& ppidOut, uint64_t& utimeOut, uint64_t& stimeOut,
                       uint64_t& cutimeOut, uint64_t& cstimeOut) {
    std::size_t rparen = line.rfind(')');
    if (rparen == std::string::npos || rparen + 2 >= line.size()) return false;
    const char* p = line.c_str() + rparen + 2;
    // Fields after ') ': state(3) ppid(4) pgrp(5) session(6) tty_nr(7) tpgid(8) flags(9)
    // minflt(10) cminflt(11) majflt(12) cmajflt(13) utime(14) stime(15) cutime(16) cstime(17)
    char state = 0;
    int ppid = 0, pgrp = 0, sess = 0, tty = 0, tpgid = 0;
    unsigned long flags = 0, minflt = 0, cminflt = 0, majflt = 0, cmajflt = 0;
    unsigned long long ut = 0, st = 0, cut = 0, cst = 0;
    int got = std::sscanf(p, "%c %d %d %d %d %d %lu %lu %lu %lu %lu %llu %llu %llu %llu",
                          &state, &ppid, &pgrp, &sess, &tty, &tpgid, &flags,
                          &minflt, &cminflt, &majflt, &cmajflt, &ut, &st, &cut, &cst);
    if (got < 15) return false;
    ppidOut = ppid;
    utimeOut = static_cast<uint64_t>(ut);
    stimeOut = static_cast<uint64_t>(st);
    cutimeOut = static_cast<uint64_t>(cut);
    cstimeOut = static_cast<uint64_t>(cst);
    return true;
}
#endif

CpuSample sampleProcessTreeCpu() {
    CpuSample s;
    s.wallSec = steadyNowSec();
#if defined(_WIN32)
    FILETIME ct{}, et{}, kt{}, ut{};
    if (GetProcessTimes(GetCurrentProcess(), &ct, &et, &kt, &ut)) {
        ULARGE_INTEGER k{}, u{};
        k.LowPart = kt.dwLowDateTime; k.HighPart = kt.dwHighDateTime;
        u.LowPart = ut.dwLowDateTime; u.HighPart = ut.dwHighDateTime;
        s.selfCpuSec = static_cast<double>(k.QuadPart + u.QuadPart) * 1e-7;
    }
#elif defined(__linux__) || defined(__ANDROID__)
    long clkTck = ::sysconf(_SC_CLK_TCK);
    if (clkTck <= 0) clkTck = 100;
    long pageSz = ::sysconf(_SC_PAGESIZE);
    if (pageSz <= 0) pageSz = 4096;
    const int myPid = static_cast<int>(::getpid());

    // Read self stat (utime, stime, plus reaped children cutime, cstime).
    std::string selfLine;
    int selfPpid = 0;
    uint64_t selfUt = 0, selfSt = 0, selfCut = 0, selfCst = 0;
    if (readAllUtf8File("/proc/self/stat", selfLine) &&
        parseProcStatLine(selfLine, selfPpid, selfUt, selfSt, selfCut, selfCst)) {
        s.selfCpuSec = static_cast<double>(selfUt + selfSt) / static_cast<double>(clkTck);
        s.childCpuSec = static_cast<double>(selfCut + selfCst) / static_cast<double>(clkTck);
    }

    // Read self RSS from /proc/self/statm
    std::string statmLine;
    if (readAllUtf8File("/proc/self/statm", statmLine)) {
        unsigned long long szPages = 0, rssPages = 0;
        if (std::sscanf(statmLine.c_str(), "%llu %llu", &szPages, &rssPages) == 2) {
            s.rssMb = static_cast<double>(rssPages) * static_cast<double>(pageSz) / (1024.0 * 1024.0);
        }
    }

    // Scan /proc/<pid>/stat for all live descendant processes so active clang/tar/curl CPU is included in real time!
    struct ProcEntry { int ppid = 0; uint64_t cpuTicks = 0; };
    std::unordered_map<int, ProcEntry> procs;
    std::error_code ec;
    for (const auto& entry : fs::directory_iterator("/proc", ec)) {
        if (ec) break;
        std::string name = entry.path().filename().string();
        if (name.empty() || !std::isdigit(static_cast<unsigned char>(name[0]))) continue;
        int pid = std::atoi(name.c_str());
        if (pid <= 0 || pid == myPid) continue;
        std::string pLine;
        std::string statPath = "/proc/" + name + "/stat";
        if (!readAllUtf8File(statPath.c_str(), pLine)) continue;
        int ppid = 0;
        uint64_t ut = 0, st = 0, cut = 0, cst = 0;
        if (parseProcStatLine(pLine, ppid, ut, st, cut, cst)) {
            procs[pid] = ProcEntry{ppid, ut + st};
        }
    }
    // Walk ancestor chain up to 8 hops to identify all descendants of myPid.
    uint64_t liveChildTicks = 0;
    int liveCount = 0;
    for (const auto& kv : procs) {
        int cur = kv.second.ppid;
        for (int hop = 0; hop < 8 && cur > 1; ++hop) {
            if (cur == myPid) {
                liveChildTicks += kv.second.cpuTicks;
                liveCount++;
                break;
            }
            auto it = procs.find(cur);
            if (it == procs.end()) break;
            cur = it->second.ppid;
        }
    }
    s.childCpuSec += static_cast<double>(liveChildTicks) / static_cast<double>(clkTck);
    s.liveChildren = liveCount;
#endif
    return s;
}

CpuUsageSnapshot computeCpuUsageLocked() {
    CpuSample cur = sampleProcessTreeCpu();
    CpuUsageSnapshot snap;
    snap.liveChildren = cur.liveChildren;
    snap.rssMb = cur.rssMb;
    int64_t nowMs = steadyNowMs();
    if (g_trace.startMs == 0) g_trace.startMs = nowMs;
    snap.uptimeMs = nowMs - g_trace.startMs;
    if (g_trace.hasLastCpu) {
        double dt = cur.wallSec - g_trace.lastCpu.wallSec;
        if (dt >= 0.02) {
            double dSelf = std::max(0.0, cur.selfCpuSec - g_trace.lastCpu.selfCpuSec);
            double dChild = std::max(0.0, cur.childCpuSec - g_trace.lastCpu.childCpuSec);
            snap.selfCpuPct = (dSelf / dt) * 100.0;
            snap.childCpuPct = (dChild / dt) * 100.0;
            snap.treeCpuPct = snap.selfCpuPct + snap.childCpuPct;
            g_trace.lastCpu = cur;
        }
    } else {
        g_trace.lastCpu = cur;
        g_trace.hasLastCpu = true;
    }
    return snap;
}

bool stderrIsTty() {
#if defined(_WIN32)
    return _isatty(_fileno(stderr)) != 0;
#else
    return ::isatty(STDERR_FILENO) != 0;
#endif
}

void clearTtyTraceLineUnderLogMutex() {
    if (g_ttyTraceLineActive) {
        std::fprintf(stderr, "\r\033[K");
        std::fflush(stderr);
        g_ttyTraceLineActive = false;
    }
}

void appendTraceJsonlLocked(const std::string& jsonLine) {
    if (g_trace.jsonlPath.empty() || isFormalNoExecMode()) return;
    std::FILE* fp = openUtf8File(g_trace.jsonlPath.c_str(), "ab");
    if (!fp) return;
    std::fwrite(jsonLine.data(), 1, jsonLine.size(), fp);
    std::fwrite("\n", 1, 1, fp);
    std::fclose(fp);
}

std::string jsonEsc(const std::string& s) {
    std::string out;
    out.reserve(s.size() + 8);
    for (unsigned char c : s) {
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[8];
                    std::snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out.push_back(static_cast<char>(c));
                }
        }
    }
    return out;
}

void emitLiveTraceStatusLocked(const CpuUsageSnapshot& snap) {
    if (g_trace.slots.empty()) return;
    int64_t nowMs = steadyNowMs();
    double elapsedSec = static_cast<double>(snap.uptimeMs) / 1000.0;
    bool anySlow = false;
    std::string activeDesc;
    int shown = 0;
    for (const auto& kv : g_trace.slots) {
        const auto& sl = kv.second;
        double nodeSec = static_cast<double>(std::max<int64_t>(0, nowMs - sl.startedMs)) / 1000.0;
        double phaseSec = static_cast<double>(std::max<int64_t>(0, nowMs - sl.phaseStartedMs)) / 1000.0;
        if (nodeSec >= 3.0) anySlow = true;
        if (shown < 4) {
            if (shown > 0) activeDesc += ", ";
            activeDesc += sl.node + ":" + sl.phase;
            if (!sl.detail.empty()) activeDesc += "[" + sl.detail + "]";
            char tbuf[48];
            std::snprintf(tbuf, sizeof(tbuf), "(%.1fs/%.1fs)", phaseSec, nodeSec);
            activeDesc += tbuf;
        }
        shown++;
    }
    if (shown > 4) {
        activeDesc += " +" + std::to_string(shown - 4) + " more";
    }

    if (snap.treeCpuPct < 15.0) {
        g_trace.lowCpuStreak++;
    } else {
        g_trace.lowCpuStreak = 0;
    }

    std::string warnTag;
    if (g_trace.lowCpuStreak >= 3) warnTag += " [WARN:LOW-CPU]";
    if (anySlow) warnTag += " [SLOW>=3s]";

    char line[1024];
    if (g_trace.totalCount > 0) {
        std::snprintf(line, sizeof(line),
            "[gcpkg:trace +%5.1fs] CPU=%5.1f%% (self=%4.1f%% child=%5.1f%% procs=%d rss=%.0fMB) done=%d/%d | active(%d): %s%s",
            elapsedSec, snap.treeCpuPct, snap.selfCpuPct, snap.childCpuPct,
            snap.liveChildren, snap.rssMb, g_trace.doneCount, g_trace.totalCount,
            shown, activeDesc.c_str(), warnTag.c_str());
    } else {
        std::snprintf(line, sizeof(line),
            "[gcpkg:trace +%5.1fs] CPU=%5.1f%% (self=%4.1f%% child=%5.1f%% procs=%d rss=%.0fMB) | active(%d): %s%s",
            elapsedSec, snap.treeCpuPct, snap.selfCpuPct, snap.childCpuPct,
            snap.liveChildren, snap.rssMb, shown, activeDesc.c_str(), warnTag.c_str());
    }

    bool isTty = stderrIsTty();
    {
        std::lock_guard<std::mutex> lk(g_logMutex);
        if (isTty) {
            std::fprintf(stderr, "\r\033[K%s", line);
            std::fflush(stderr);
            g_ttyTraceLineActive = true;
        } else {
            std::fprintf(stderr, "%s\n", line);
            std::fflush(stderr);
        }
    }
}

void stopTraceMonitor() {
    std::thread th;
    {
        std::lock_guard<std::mutex> lk(g_trace.mu);
        if (!g_trace.monitorRunning) return;
        g_trace.monitorRunning = false;
        g_trace.cv.notify_all();
        th = std::move(g_trace.monitorThread);
    }
    if (th.joinable()) th.join();
    std::lock_guard<std::mutex> lk(g_logMutex);
    clearTtyTraceLineUnderLogMutex();
}

void startTraceMonitor(int intervalMs) {
    if (intervalMs < 200) intervalMs = 200;
    if (intervalMs > 10000) intervalMs = 10000;
    std::lock_guard<std::mutex> lk(g_trace.mu);
    g_trace.intervalMs = intervalMs;
    g_trace.enabled = true;
    if (g_trace.startMs == 0) g_trace.startMs = steadyNowMs();
    if (!g_trace.hasLastCpu) {
        g_trace.lastCpu = sampleProcessTreeCpu();
        g_trace.hasLastCpu = true;
    }
    if (g_trace.monitorRunning) return;
    g_trace.monitorRunning = true;
    g_trace.monitorThread = std::thread([]() {
        while (true) {
            std::unique_lock<std::mutex> ulk(g_trace.mu);
            int waitMs = g_trace.intervalMs;
            g_trace.cv.wait_for(ulk, std::chrono::milliseconds(waitMs), []() {
                return !g_trace.monitorRunning;
            });
            if (!g_trace.monitorRunning) break;
            if (!g_trace.enabled) continue;
            CpuUsageSnapshot snap = computeCpuUsageLocked();
            emitLiveTraceStatusLocked(snap);
        }
    });
}

void handleSignal(int) {
    setInterrupted(true);
}

#if defined(_WIN32)
BOOL WINAPI winCtrlHandler(DWORD ctrlType) {
    switch (ctrlType) {
        case CTRL_C_EVENT:
        case CTRL_BREAK_EVENT:
        case CTRL_CLOSE_EVENT:
        case CTRL_SHUTDOWN_EVENT:
            setInterrupted(true);
            return TRUE;
        default:
            return FALSE;
    }
}
#endif

#if defined(_WIN32)
std::wstring utf8ToWide(const char* s) {
    if (!s || !*s) return L"";
    int n = MultiByteToWideChar(CP_UTF8, 0, s, -1, nullptr, 0);
    if (n <= 1) return L"";
    std::wstring w(static_cast<std::size_t>(n - 1), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s, -1, w.data(), n - 1);
    return w;
}

fs::path fsPathFromUtf8(const char* s) {
    if (!s || !*s) return fs::path();
    std::wstring w = utf8ToWide(s);
    return w.empty() ? fs::path(s) : fs::path(w);
}

fs::path fsPathFromUtf8(const std::string& s) {
    return fsPathFromUtf8(s.c_str());
}

std::FILE* openUtf8File(const char* path, const char* mode) {
    std::wstring wp = utf8ToWide(path);
    std::wstring wm = utf8ToWide(mode);
    if (!wp.empty() && !wm.empty()) return _wfopen(wp.c_str(), wm.c_str());
    return std::fopen(path, mode);
}
#else
fs::path fsPathFromUtf8(const char* s) {
    return fs::path(s ? s : "");
}

fs::path fsPathFromUtf8(const std::string& s) {
    return fs::path(s);
}

std::FILE* openUtf8File(const char* path, const char* mode) {
    return std::fopen(path, mode);
}
#endif

bool readAllUtf8File(const char* path, std::string& out) {
    out.clear();
    std::FILE* fp = openUtf8File(path, "rb");
    if (!fp) return false;
    char buf[8192];
    std::size_t n = 0;
    while ((n = std::fread(buf, 1, sizeof(buf), fp)) > 0) {
        out.append(buf, n);
    }
    bool err = (std::ferror(fp) != 0);
    std::fclose(fp);
    return !err;
}

using LuaFn = int (*)(lua_State*);

RuntimeConfig* configOf(lua_State* L) {
    return static_cast<RuntimeConfig*>(lua_touserdata(L, lua_upvalueindex(1)));
}

void pushEnv(lua_State* L) {
    lua_pushlightuserdata(L, &kEnvKey);
    lua_rawget(L, LUA_REGISTRYINDEX);
}

void pushLoaded(lua_State* L) {
    lua_pushlightuserdata(L, &kLoadedKey);
    lua_rawget(L, LUA_REGISTRYINDEX);
    if (!lua_istable(L, -1)) {
        lua_pop(L, 1);
        lua_newtable(L);
        lua_pushlightuserdata(L, &kLoadedKey);
        lua_pushvalue(L, -2);
        lua_rawset(L, LUA_REGISTRYINDEX);
    }
}

void reg(lua_State* L, RuntimeConfig* c, const char* name, LuaFn fn) {
    lua_pushlightuserdata(L, c);
    lua_pushcclosure(L, fn, 1);
    lua_setfield(L, -2, name);
}

std::string optStr(lua_State* L, int idx, const char* key, const std::string& def = "") {
    lua_getfield(L, idx, key);
    std::string out = def;
    if (lua_isstring(L, -1)) out = lua_tostring(L, -1);
    lua_pop(L, 1);
    return out;
}

bool optBool(lua_State* L, int idx, const char* key, bool def = false) {
    lua_getfield(L, idx, key);
    bool out = def;
    if (lua_isboolean(L, -1)) out = lua_toboolean(L, -1) != 0;
    lua_pop(L, 1);
    return out;
}

int64_t optInt64(lua_State* L, int idx, const char* key, int64_t def = 0) {
    lua_getfield(L, idx, key);
    int64_t out = def;
    if (lua_isinteger(L, -1)) out = static_cast<int64_t>(lua_tointeger(L, -1));
    else if (lua_isnumber(L, -1)) out = static_cast<int64_t>(lua_tonumber(L, -1));
    lua_pop(L, 1);
    return out;
}

bool parseExec(lua_State* L, bool capture, ExecOptions& o, std::string& err) {
    int idx = lua_absindex(L, 1);
    if (!lua_istable(L, idx)) {
        err = "exec options must be a table";
        return false;
    }
    o.capture = capture;
    o.merge_stderr = optBool(L, idx, "merge_stderr", false);
    o.clean_env = optBool(L, idx, "clean_env", false);
    o.new_pgroup = optBool(L, idx, "new_pgroup", true);
    o.pipe_stdin = optBool(L, idx, "pipe_stdin", false);
    o.pipe_stdout = optBool(L, idx, "pipe_stdout", false);
    o.pipe_stderr = optBool(L, idx, "pipe_stderr", false);
    o.pipe_ctrl = optBool(L, idx, "pipe_ctrl", false);

    lua_getfield(L, idx, "cmd");
    if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        lua_getfield(L, idx, "argv");
    }
    if (lua_istable(L, -1)) {
        lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, -1));
        for (lua_Integer i = 1; i <= n; ++i) {
            lua_rawgeti(L, -1, i);
            if (!lua_isstring(L, -1)) {
                lua_pop(L, 2);
                err = "exec: cmd[" + std::to_string(i) + "] must be a string";
                return false;
            }
            o.argv.emplace_back(lua_tostring(L, -1));
            lua_pop(L, 1);
        }
    } else if (lua_isstring(L, -1)) {
        o.argv.emplace_back(lua_tostring(L, -1));
    }
    lua_pop(L, 1);

    o.cwd = optStr(L, idx, "cwd");
    o.log = optStr(L, idx, "log");
    o.quiet = optBool(L, idx, "quiet");

    lua_getfield(L, idx, "env");
    if (lua_istable(L, -1)) {
        lua_pushnil(L);
        while (lua_next(L, -2) != 0) {
            if (lua_type(L, -2) == LUA_TSTRING && lua_isstring(L, -1)) {
                o.env[lua_tostring(L, -2)] = lua_tostring(L, -1);
            }
            lua_pop(L, 1);
        }
    }
    lua_pop(L, 1);

    lua_getfield(L, idx, "limits");
    if (lua_istable(L, -1)) {
        o.limits.memory_mb = optInt64(L, -1, "memory_mb", 0);
        o.limits.cpu_seconds = optInt64(L, -1, "cpu_seconds", 0);
        o.limits.max_fds = optInt64(L, -1, "max_fds", 0);
        o.limits.max_pids = optInt64(L, -1, "max_pids", 0);
    }
    lua_pop(L, 1);
    return true;
}

// ---------------------------------------------------------------- process ---

void assertNotFormalProcessApi(const char* api) {
    if (isFormalNoExecMode()) {
        std::fprintf(stderr,
            "FATAL [E_FORMAL_REAL_PROCESS_FORBIDDEN]: C++20 microkernel aborted real process API %s() "
            "during formal verification! Port/plugin must short-circuit via ctx.sim/ctx.intent.\n", api);
        std::fflush(stderr);
        std::abort();
    }
}

int l_exec(lua_State* L) {
    assertNotFormalProcessApi("sys.exec");
    RuntimeConfig* c = configOf(L);
    char errBuf[256] = {0};
    bool hasErr = false;
    int exitCode = 0;
    {
        ExecOptions o;
        std::string err;
        if (!parseExec(L, false, o, err)) {
            std::snprintf(errBuf, sizeof(errBuf), "%s", err.c_str());
            hasErr = true;
        } else if (o.argv.empty()) {
            std::snprintf(errBuf, sizeof(errBuf), "exec: empty command");
            hasErr = true;
        } else {
            if (c->verbose.load(std::memory_order_relaxed)) {
                std::string line = "[gcpkg:cmd]";
                for (const auto& a : o.argv) line += " " + a;
                std::lock_guard<std::mutex> lock(g_logMutex);
                std::cout << line << std::endl;
            }
            {
                ScopedExecSlot execSlot;
                exitCode = execute(o).code;
            }
        }
    }
    if (hasErr) return luaL_error(L, "%s", errBuf);
    lua_pushinteger(L, exitCode);
    return 1;
}

int l_capture(lua_State* L) {
    assertNotFormalProcessApi("sys.capture");
    char errBuf[256] = {0};
    bool hasErr = false;
    {
        ExecOptions o;
        std::string err;
        if (!parseExec(L, true, o, err)) {
            std::snprintf(errBuf, sizeof(errBuf), "%s", err.c_str());
            hasErr = true;
        } else {
            ExecResult r;
            {
                ScopedExecSlot execSlot;
                r = execute(o);
            }
            lua_pushinteger(L, r.code);
            lua_pushlstring(L, r.out.data(), r.out.size());
            lua_pushlstring(L, r.err.data(), r.err.size());
        }
    }
    if (hasErr) return luaL_error(L, "%s", errBuf);
    return 3;
}

int l_spawn_bg(lua_State* L) {
    assertNotFormalProcessApi("sys.spawn_bg");
    char errBuf[256] = {0};
    bool hasErr = false;
    int64_t id = -1;
    {
        ExecOptions o;
        std::string err;
        if (!parseExec(L, false, o, err)) {
            std::snprintf(errBuf, sizeof(errBuf), "%s", err.c_str());
            hasErr = true;
        } else {
            id = spawnBackground(o);
        }
    }
    if (hasErr) return luaL_error(L, "%s", errBuf);
    lua_pushinteger(L, static_cast<lua_Integer>(id));
    return 1;
}

int l_spawn_channel(lua_State* L) {
    assertNotFormalProcessApi("sys.spawn_channel");
    char errBuf[256] = {0};
    bool hasErr = false;
    ChannelHandle h;
    {
        ExecOptions o;
        std::string err;
        if (!parseExec(L, false, o, err)) {
            std::snprintf(errBuf, sizeof(errBuf), "%s", err.c_str());
            hasErr = true;
        } else {
            h = spawnChannel(o);
        }
    }
    if (hasErr) return luaL_error(L, "%s", errBuf);
    if (h.id <= 0) {
        lua_pushnil(L);
        return 1;
    }
    lua_createtable(L, 0, 6);
    lua_pushinteger(L, static_cast<lua_Integer>(h.id));
    lua_setfield(L, -2, "id");
    lua_pushinteger(L, static_cast<lua_Integer>(h.pid));
    lua_setfield(L, -2, "pid");
    lua_pushboolean(L, h.has_stdin ? 1 : 0);
    lua_setfield(L, -2, "has_stdin");
    lua_pushboolean(L, h.has_stdout ? 1 : 0);
    lua_setfield(L, -2, "has_stdout");
    lua_pushboolean(L, h.has_stderr ? 1 : 0);
    lua_setfield(L, -2, "has_stderr");
    lua_pushboolean(L, h.has_ctrl ? 1 : 0);
    lua_setfield(L, -2, "has_ctrl");
    return 1;
}

int l_channel_read(lua_State* L) {
    int64_t id = static_cast<int64_t>(luaL_checkinteger(L, 1));
    int stream = static_cast<int>(luaL_optinteger(L, 2, 1));
    lua_Integer rawMax = luaL_optinteger(L, 3, 65536);
    if (rawMax < 1) rawMax = 1;
    if (rawMax > 16 * 1024 * 1024) rawMax = 16 * 1024 * 1024;
    std::size_t maxBytes = static_cast<std::size_t>(rawMax);
    std::string buf;
    int status = readChannel(id, stream, buf, maxBytes);
    if (status < 0) {
        lua_pushnil(L);
        lua_pushboolean(L, 1);  // eof = true
        return 2;
    }
    lua_pushlstring(L, buf.data(), buf.size());
    lua_pushboolean(L, 0);  // eof = false
    return 2;
}

int l_channel_write(lua_State* L) {
    int64_t id = static_cast<int64_t>(luaL_checkinteger(L, 1));
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 2, &len);
    int stream = static_cast<int>(luaL_optinteger(L, 3, 0));
    std::size_t written = 0;
    bool ok = writeChannel(id, data, len, written, stream);
    lua_pushboolean(L, ok ? 1 : 0);
    lua_pushinteger(L, static_cast<lua_Integer>(written));
    return 2;
}

int l_ctrl_has(lua_State* L) {
    lua_pushboolean(L, hasCtrlChannel() ? 1 : 0);
    return 1;
}

int l_ctrl_read(lua_State* L) {
    lua_Integer rawMax = luaL_optinteger(L, 1, 65536);
    if (rawMax < 1) rawMax = 1;
    if (rawMax > 16 * 1024 * 1024) rawMax = 16 * 1024 * 1024;
    std::string buf;
    int status = readCtrl(buf, static_cast<std::size_t>(rawMax));
    if (status < 0) {
        lua_pushnil(L);
        lua_pushboolean(L, 1);
        return 2;
    }
    lua_pushlstring(L, buf.data(), buf.size());
    lua_pushboolean(L, 0);
    return 2;
}

int l_ctrl_write(lua_State* L) {
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 1, &len);
    lua_pushboolean(L, writeCtrl(data, len) ? 1 : 0);
    return 1;
}

int l_ctrl_poll(lua_State* L) {
    int timeoutMs = static_cast<int>(luaL_optinteger(L, 1, 50));
    lua_pushboolean(L, pollCtrl(timeoutMs) ? 1 : 0);
    return 1;
}

int l_channel_close(lua_State* L) {
    int64_t id = static_cast<int64_t>(luaL_checkinteger(L, 1));
    int stream = static_cast<int>(luaL_optinteger(L, 2, 0));
    closeChannelStream(id, stream);
    return 0;
}

int l_poll_channels(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    int timeoutMs = static_cast<int>(luaL_optinteger(L, 2, 50));
    bool includeStdin = lua_toboolean(L, 3) != 0;
    std::vector<int64_t> ids;
    lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, 1));
    ids.reserve(static_cast<std::size_t>(n));
    for (lua_Integer i = 1; i <= n; ++i) {
        lua_rawgeti(L, 1, i);
        if (lua_isinteger(L, -1)) ids.push_back(static_cast<int64_t>(lua_tointeger(L, -1)));
        lua_pop(L, 1);
    }
    bool stdinReady = false;
    auto ready = pollChannels(ids, timeoutMs, includeStdin, &stdinReady);
    lua_createtable(L, static_cast<int>(ready.size()), 0);
    markAsArray(L, -1);
    for (std::size_t i = 0; i < ready.size(); ++i) {
        lua_pushinteger(L, static_cast<lua_Integer>(ready[i]));
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    lua_pushboolean(L, stdinReady ? 1 : 0);
    return 2;
}

int l_stdin_isatty(lua_State* L) {
    lua_pushboolean(L, stdinIsTty() ? 1 : 0);
    return 1;
}

int l_stdin_read(lua_State* L) {
    lua_Integer rawMax = luaL_optinteger(L, 1, 65536);
    if (rawMax < 1) rawMax = 1;
    if (rawMax > 16 * 1024 * 1024) rawMax = 16 * 1024 * 1024;
    std::string buf;
    int status = readStdin(buf, static_cast<std::size_t>(rawMax));
    if (status < 0) {
        lua_pushnil(L);
        lua_pushboolean(L, 1);  // eof = true
        return 2;
    }
    lua_pushlstring(L, buf.data(), buf.size());
    lua_pushboolean(L, 0);  // eof = false
    return 2;
}

int l_stdout_write(lua_State* L) {
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 1, &len);
    std::lock_guard<std::mutex> lock(g_logMutex);
    if (len > 0) std::fwrite(data, 1, len, stdout);
    std::fflush(stdout);
    lua_pushboolean(L, 1);
    return 1;
}

int l_stderr_write(lua_State* L) {
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 1, &len);
    std::lock_guard<std::mutex> lock(g_logMutex);
    if (len > 0) std::fwrite(data, 1, len, stderr);
    std::fflush(stderr);
    lua_pushboolean(L, 1);
    return 1;
}

int l_pid_alive(lua_State* L) {
    int64_t pid = static_cast<int64_t>(luaL_checkinteger(L, 1));
    lua_pushboolean(L, isPidAlive(pid) ? 1 : 0);
    return 1;
}

int l_pid_start_time(lua_State* L) {
    int64_t pid = static_cast<int64_t>(luaL_checkinteger(L, 1));
    lua_pushinteger(L, static_cast<lua_Integer>(getPidStartTime(pid)));
    return 1;
}

int l_poll_pid(lua_State* L) {
    int64_t id = static_cast<int64_t>(luaL_checkinteger(L, 1));
    bool running = false;
    int code = 0;
    pollProcess(id, running, code);
    lua_pushboolean(L, running ? 1 : 0);
    if (running) lua_pushnil(L);
    else lua_pushinteger(L, code);
    return 2;
}

int l_stop_pid(lua_State* L) {
    int64_t id = static_cast<int64_t>(luaL_checkinteger(L, 1));
    int timeoutMs = static_cast<int>(luaL_optinteger(L, 2, 2000));
    lua_pushinteger(L, stopProcess(id, timeoutMs));
    return 1;
}

int l_sleep_ms(lua_State* L) {
    int ms = static_cast<int>(luaL_optinteger(L, 1, 10));
    if (ms <= 0 || isInterrupted()) return 0;
#if defined(_WIN32)
    int remaining = ms;
    while (remaining > 0 && !isInterrupted()) {
        int slice = remaining > 10 ? 10 : remaining;
        std::this_thread::sleep_for(std::chrono::milliseconds(slice));
        remaining -= slice;
    }
#else
    // Interruptible sleep via ::poll(nullptr, 0, slice): wakes in <1ms on SIGINT/SIGTERM
    // because gcpkg installs sigaction without SA_RESTART (Boundary #53 / AC-006).
    auto deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(ms);
    while (!isInterrupted()) {
        auto rem = std::chrono::duration_cast<std::chrono::milliseconds>(
            deadline - std::chrono::steady_clock::now()).count();
        if (rem <= 0) break;
        int slice = rem > 50 ? 50 : static_cast<int>(rem);
        int pr = ::poll(nullptr, 0, slice);
        if (pr < 0 && errno == EINTR && isInterrupted()) break;
    }
#endif
    return 0;
}

int l_interrupted(lua_State* L) {
    lua_pushboolean(L, isInterrupted() ? 1 : 0);
    return 1;
}

void assertNotFormalRealMutation(const char* op, const char* target);

std::string stripTrailingSeparators(std::string raw) {
    while (raw.size() > 1 && (raw.back() == '/' || raw.back() == '\\')) {
        if (raw.size() == 3 && raw[1] == ':') break;  // keep Windows drive root "C:/"
        raw.pop_back();
    }
    return raw;
}

int l_lock_file(lua_State* L) {
    std::string path = luaL_checkstring(L, 1);
    assertNotFormalRealMutation("fs.lock_file", path.c_str());
    bool exclusive = lua_isnoneornil(L, 2) ? true : (lua_toboolean(L, 2) != 0);
    bool blocking = lua_isnoneornil(L, 3) ? true : (lua_toboolean(L, 3) != 0);
    int64_t id = lockFile(path, exclusive, blocking);
    if (id <= 0) {
        lua_pushnil(L);
        return 1;
    }
    lua_pushinteger(L, static_cast<lua_Integer>(id));
    return 1;
}

int l_unlock_file(lua_State* L) {
    int64_t id = static_cast<int64_t>(luaL_checkinteger(L, 1));
    unlockFile(id);
    return 0;
}

// ---------------------------------------------------------------- filesystem -

int l_now(lua_State* L) {
    using namespace std::chrono;
    double seconds = duration<double>(steady_clock::now().time_since_epoch()).count();
    lua_pushnumber(L, seconds);
    return 1;
}

int l_now_ms(lua_State* L) {
    using namespace std::chrono;
    auto ms = duration_cast<milliseconds>(steady_clock::now().time_since_epoch()).count();
    lua_pushinteger(L, static_cast<lua_Integer>(ms));
    return 1;
}

int l_size(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.size", path, false, false);
    std::error_code ec;
    auto n = fs::file_size(fsPathFromUtf8(path), ec);
    lua_pushinteger(L, ec ? 0 : static_cast<lua_Integer>(n));
    return 1;
}

int l_mtime(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.mtime", path, false, false);
#if defined(_WIN32)
    struct _stat64 st {};
    std::wstring wp = utf8ToWide(path);
    int rc = wp.empty() ? ::_stat64(path, &st) : ::_wstat64(wp.c_str(), &st);
    if (rc != 0) {
        lua_pushinteger(L, 0);
        return 1;
    }
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_mtime));
    return 1;
#else
    struct stat st {};
    if (::stat(path, &st) != 0) {
        lua_pushinteger(L, 0);
        return 1;
    }
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_mtime));
    return 1;
#endif
}

int l_read(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.read", path, false, false);
    std::string pathStr(path);
    if (isFormalNoExecMode() || isImmutablePkgSharePath(pathStr)) {
        std::string cached;
        if (readFileMaybeImmutableCached(pathStr, cached)) {
            lua_pushlstring(L, cached.data(), cached.size());
            return 1;
        }
        lua_pushnil(L);
        lua_pushfstring(L, "cannot read %s", path);
        return 2;
    }
    std::FILE* fp = openUtf8File(path, "rb");
    if (!fp) {
        lua_pushnil(L);
        lua_pushfstring(L, "cannot read %s", path);
        return 2;
    }
    std::string data;
#if defined(_WIN32)
    struct _stat64 st {};
    if (::_fstat64(::_fileno(fp), &st) == 0 && (st.st_mode & _S_IFREG) &&
        st.st_size > 0 && st.st_size <= (512LL * 1024 * 1024)) {
#else
    struct stat st {};
    if (::fstat(::fileno(fp), &st) == 0 && S_ISREG(st.st_mode) &&
        st.st_size > 0 && st.st_size <= (512LL * 1024 * 1024)) {
#endif
        data.resize(static_cast<std::size_t>(st.st_size));
        std::size_t total = 0;
        while (total < data.size()) {
            std::size_t got = std::fread(data.data() + total, 1, data.size() - total, fp);
            if (got == 0) break;
            total += got;
        }
        data.resize(total);
    } else {
        char buf[8192];
        std::size_t n = 0;
        while ((n = std::fread(buf, 1, sizeof(buf), fp)) > 0) {
            data.append(buf, n);
        }
    }
    std::fclose(fp);
    lua_pushlstring(L, data.data(), data.size());
    return 1;
}

int l_read_head(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.read_head", path, false, false);
    lua_Integer maxBytes = luaL_optinteger(L, 2, 64);
    if (maxBytes < 0) maxBytes = 0;
    if (maxBytes > 1048576) maxBytes = 1048576;
    std::FILE* fp = openUtf8File(path, "rb");
    if (!fp) {
        lua_pushnil(L);
        return 1;
    }
    std::string buf(static_cast<std::size_t>(maxBytes), '\0');
    std::size_t n = maxBytes > 0 ? std::fread(buf.data(), 1, buf.size(), fp) : 0;
    std::fclose(fp);
    lua_pushlstring(L, buf.data(), n);
    return 1;
}

void assertNotFormalRealMutation(const char* op, const char* target) {
    if (isFormalNoExecMode()) {
        std::fprintf(stderr,
            "FATAL [E_FORMAL_REAL_FS_WRITE_FORBIDDEN]: C++20 microkernel aborted real OS filesystem mutation %s('%s') "
            "during formal verification! Port/plugin must write only to virtual ctx.fs.\n",
            op, target ? target : "<null>");
        std::fflush(stderr);
        std::abort();
    }
}

int l_lock_formal_mode(lua_State* L) {
    lockFormalNoExecMode();
    lua_pushboolean(L, 1);
    return 1;
}

int l_is_formal_mode(lua_State* L) {
    lua_pushboolean(L, isFormalNoExecMode() ? 1 : 0);
    return 1;
}

int l_formal_kernel_guard(lua_State* L) {
    std::string s = formalKernelGuardStatus();
    lua_pushlstring(L, s.data(), s.size());
    return 1;
}

int l_register_allowed_exec(lua_State* L) {
    const char* fullPath = luaL_checkstring(L, 1);
    const char* source = luaL_optstring(L, 2, "store");
    const char* owner = luaL_optstring(L, 3, "unknown");
    std::string err;
    if (!registerAllowedExecutable(fullPath, source, owner, err)) {
        return luaL_error(L, "%s", err.c_str());
    }
    lua_pushboolean(L, 1);
    return 1;
}

int l_clear_allowed_exec(lua_State* L) {
    clearAllowedExecutables();
    lua_pushboolean(L, 1);
    return 1;
}

int l_set_exec_allowlist_enforced(lua_State* L) {
    bool en = lua_toboolean(L, 1) != 0;
    setExecAllowlistEnforced(en);
    lua_pushboolean(L, 1);
    return 1;
}

int l_is_exec_allowlist_enforced(lua_State* L) {
    lua_pushboolean(L, isExecAllowlistEnforced() ? 1 : 0);
    return 1;
}

int l_list_allowed_exec(lua_State* L) {
    auto list = listAllowedExecutables();
    lua_createtable(L, static_cast<int>(list.size()), 0);
    for (std::size_t i = 0; i < list.size(); ++i) {
        lua_createtable(L, 0, 4);
        lua_pushlstring(L, list[i].exact_path.data(), list[i].exact_path.size());
        lua_setfield(L, -2, "path");
        lua_pushlstring(L, list[i].canonical_path.data(), list[i].canonical_path.size());
        lua_setfield(L, -2, "canonical_path");
        lua_pushlstring(L, list[i].source.data(), list[i].source.size());
        lua_setfield(L, -2, "source");
        lua_pushlstring(L, list[i].owner.data(), list[i].owner.size());
        lua_setfield(L, -2, "owner");
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

int l_list_observed_exec(lua_State* L) {
    auto list = listObservedExecutions();
    lua_createtable(L, static_cast<int>(list.size()), 0);
    for (std::size_t i = 0; i < list.size(); ++i) {
        lua_pushlstring(L, list[i].data(), list[i].size());
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

int l_fs_gate_configure(lua_State* L) {
    RuntimeConfig* c = configOf(L);
    const char* storeRoot = luaL_checkstring(L, 1);
    std::vector<std::string> extraReads;
    if (c) {
        if (!c->share.empty()) extraReads.push_back(c->share);
        if (!c->exeDir.empty()) extraReads.push_back(c->exeDir);
        for (const auto& r : c->snapshotRoots()) {
            if (!r.empty()) extraReads.push_back(r);
        }
    }
    fsGateConfigure(storeRoot, extraReads);
    lua_pushboolean(L, 1);
    return 1;
}

int l_fs_gate_allow_read(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    fsGateAllowRead(path);
    lua_pushboolean(L, 1);
    return 1;
}

int l_fs_gate_allow_write(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    fsGateAllowWrite(path);
    lua_pushboolean(L, 1);
    return 1;
}

int l_fs_gate_revoke_write(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    fsGateRevokeWrite(path);
    lua_pushboolean(L, 1);
    return 1;
}

int l_fs_gate_set_enforced(lua_State* L) {
    bool en = lua_toboolean(L, 1) != 0;
    fsGateSetEnforced(en);
    lua_pushboolean(L, 1);
    return 1;
}

int l_fs_gate_is_enforced(lua_State* L) {
    lua_pushboolean(L, fsGateIsEnforced() ? 1 : 0);
    return 1;
}

int l_fatal_abort(lua_State* L) {
    const char* code = luaL_optstring(L, 1, "E_FATAL_ABORT");
    const char* msg = luaL_optstring(L, 2, "fatal microkernel invariant violation");
    fatalAbort(code, msg);
}

int l_write(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertNotFormalRealMutation("fs.write", path);
    assertFsGateAllowed("fs.write", path, true, false);
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 2, &len);
    std::FILE* fp = openUtf8File(path, "wb");
    if (!fp) return luaL_error(L, "cannot write %s: %s", path, std::strerror(errno));
    bool ok = (len == 0) || (std::fwrite(data, 1, len, fp) == len);
    if (std::fclose(fp) != 0) ok = false;
    invalidateFileCachesFor(path, false);
    if (!ok) return luaL_error(L, "write failed for %s: %s", path, std::strerror(errno));
    lua_pushboolean(L, 1);
    return 1;
}

int l_append(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertNotFormalRealMutation("fs.append", path);
    assertFsGateAllowed("fs.append", path, true, false);
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 2, &len);
    std::FILE* fp = openUtf8File(path, "ab");
    if (!fp) return luaL_error(L, "cannot append to %s: %s", path, std::strerror(errno));
    bool ok = (len == 0) || (std::fwrite(data, 1, len, fp) == len);
    if (std::fclose(fp) != 0) ok = false;
    invalidateFileCachesFor(path, false);
    if (!ok) return luaL_error(L, "append failed for %s: %s", path, std::strerror(errno));
    lua_pushboolean(L, 1);
    return 1;
}

int l_mkdir(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertNotFormalRealMutation("fs.mkdir", path);
    assertFsGateAllowed("fs.mkdir", path, true, false);
    std::error_code ec;
    fs::create_directories(fsPathFromUtf8(path), ec);
    lua_pushboolean(L, ec ? 0 : 1);
    return 1;
}

int l_rm(lua_State* L) {
    std::string raw = luaL_checkstring(L, 1);
    assertNotFormalRealMutation("fs.rm", raw.c_str());
    assertFsGateAllowed("fs.rm", raw, true, true);
    if (raw.empty()) {
        lua_pushboolean(L, 0);
        return 1;
    }
    // Boundary #18 / #79: NEVER follow a trailing-slash symlink (`fs::remove_all("/a/link/")`
    // would dereference the symlink and wipe the target directory on POSIX!).
    raw = stripTrailingSeparators(std::move(raw));
    std::error_code ec;
    fs::path p = fsPathFromUtf8(raw);
    // Defensive guard: never allow removing a filesystem root ("/" or "C:/").
    if (p == p.root_path()) {
        lua_pushboolean(L, 0);
        return 1;
    }
    fs::file_status st = fs::symlink_status(p, ec);
    if (!ec && fs::is_symlink(st)) {
        fs::remove(p, ec);
        invalidateFileCachesFor(raw, true);
        lua_pushboolean(L, ec ? 0 : 1);
        return 1;
    }
    fs::remove_all(p, ec);
    invalidateFileCachesFor(raw, true);
    lua_pushboolean(L, ec ? 0 : 1);
    return 1;
}

int l_copy(lua_State* L) {
    const char* src = luaL_checkstring(L, 1);
    const char* dst = luaL_checkstring(L, 2);
    assertNotFormalRealMutation("fs.copy", dst);
    assertFsGateAllowed("fs.copy:src", src, false, false);
    assertFsGateAllowed("fs.copy:dst", dst, true, true);
    std::error_code ec;
    fs::path srcPath = fsPathFromUtf8(src);
    fs::path dstPath = fsPathFromUtf8(stripTrailingSeparators(dst));
    if (dstPath.has_parent_path()) fs::create_directories(dstPath.parent_path(), ec);
    // Never follow an existing symlink at `dst` (which would clobber external targets!).
    std::error_code lec;
    fs::file_status dstSt = fs::symlink_status(dstPath, lec);
    if (!lec && fs::is_symlink(dstSt)) {
        fs::remove(dstPath, lec);
    } else {
        std::error_code eqEc;
        if (fs::equivalent(srcPath, dstPath, eqEc) && !eqEc) {
            lua_pushboolean(L, 1);
            return 1;
        }
    }
    ec.clear();
    bool ok = fs::copy_file(srcPath, dstPath, fs::copy_options::overwrite_existing, ec) && !ec;
    invalidateFileCachesFor(dst, false);
    lua_pushboolean(L, ok ? 1 : 0);
    return 1;
}

bool isSafeRelPath(const std::string& rel) {
    if (rel.empty()) return false;
    if (rel[0] == '/' || rel[0] == '\\') return false;
    if (rel.size() >= 2 && std::isalpha(static_cast<unsigned char>(rel[0])) && rel[1] == ':') return false;
    std::size_t i = 0;
    while (i <= rel.size()) {
        std::size_t j = rel.find_first_of("/\\", i);
        std::string seg = (j == std::string::npos) ? rel.substr(i) : rel.substr(i, j - i);
        if (seg == "..") return false;
        if (j == std::string::npos) break;
        i = j + 1;
    }
    return true;
}

int l_copy_files(lua_State* L) {
    const char* srcRootC = luaL_checkstring(L, 1);
    const char* dstRootC = luaL_checkstring(L, 2);
    luaL_checktype(L, 3, LUA_TTABLE);
    assertNotFormalRealMutation("fs.copy_files", dstRootC);
    assertFsGateAllowed("fs.copy_files:src", srcRootC, false, false);
    assertFsGateAllowed("fs.copy_files:dst", dstRootC, true, false);

    std::string srcRootStr = stripTrailingSeparators(srcRootC);
    std::string dstRootStr = stripTrailingSeparators(dstRootC);
    fs::path srcRoot = fsPathFromUtf8(srcRootStr);
    fs::path dstRoot = fsPathFromUtf8(dstRootStr);

    lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, 3));
    std::vector<std::string> rels;
    rels.reserve(static_cast<std::size_t>(n > 0 ? n : 0));
    std::unordered_set<std::string> parentDirs;
    for (lua_Integer i = 1; i <= n; ++i) {
        lua_rawgeti(L, 3, i);
        if (!lua_isstring(L, -1)) {
            lua_pop(L, 1);
            return luaL_error(L, "fs.copy_files: relPaths[%d] must be a string", static_cast<int>(i));
        }
        std::string rel = lua_tostring(L, -1);
        lua_pop(L, 1);
        if (!isSafeRelPath(rel)) {
            return luaL_error(L, "E_SANDBOX_VIOLATION: unsafe relative path in copy_files: %s", rel.c_str());
        }
        std::size_t slash = rel.find_last_of("/\\");
        if (slash != std::string::npos && slash > 0) {
            parentDirs.insert(rel.substr(0, slash));
        }
        rels.push_back(std::move(rel));
    }

    std::error_code dirEc;
    fs::create_directories(dstRoot, dirEc);
    for (const auto& pd : parentDirs) {
        std::error_code pec;
        fs::create_directories(dstRoot / fsPathFromUtf8(pd), pec);
    }

    std::atomic<std::size_t> nextIdx{0};
    std::atomic<bool> failed{false};
    std::mutex errMu;
    std::string firstErr;

    auto worker = [&]() {
        while (true) {
            std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
            if (idx >= rels.size() || failed.load(std::memory_order_relaxed)) break;
            fs::path sp = srcRoot / fsPathFromUtf8(rels[idx]);
            fs::path dp = dstRoot / fsPathFromUtf8(rels[idx]);
            std::error_code lec;
            fs::file_status dstSt = fs::symlink_status(dp, lec);
            if (!lec && fs::is_symlink(dstSt)) {
                fs::remove(dp, lec);
            }
            std::error_code ec;
            bool ok = fs::copy_file(sp, dp, fs::copy_options::overwrite_existing, ec) && !ec;
            if (!ok) {
                failed.store(true, std::memory_order_relaxed);
                std::lock_guard<std::mutex> lk(errMu);
                if (firstErr.empty()) {
                    firstErr = "copy_files failed for '" + rels[idx] + "': " + ec.message();
                }
                break;
            }
        }
    };

    unsigned hw = std::thread::hardware_concurrency();
    std::size_t nThreads = (rels.size() >= 8)
        ? std::min<std::size_t>({ std::max<std::size_t>(static_cast<std::size_t>(hw ? hw : 4), static_cast<std::size_t>(16)), static_cast<std::size_t>(16), rels.size() })
        : 1;
    if (nThreads <= 1) {
        worker();
    } else {
        std::vector<std::thread> pool;
        pool.reserve(nThreads);
        for (std::size_t t = 0; t < nThreads; ++t) pool.emplace_back(worker);
        for (auto& th : pool) th.join();
    }

    invalidateFileCachesFor(dstRootStr, true);
    if (failed.load(std::memory_order_relaxed)) {
        lua_pushboolean(L, 0);
        lua_pushlstring(L, firstErr.data(), firstErr.size());
        return 2;
    }
    lua_pushboolean(L, 1);
    return 1;
}

int l_sha256_files(lua_State* L) {
    const char* rootC = luaL_checkstring(L, 1);
    luaL_checktype(L, 2, LUA_TTABLE);
    assertFsGateAllowed("fs.sha256_files", rootC, false, false);
    std::string rootStr = stripTrailingSeparators(rootC);
    fs::path rootPath = fsPathFromUtf8(rootStr);

    lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, 2));
    std::vector<std::string> rels;
    rels.reserve(static_cast<std::size_t>(n > 0 ? n : 0));
    for (lua_Integer i = 1; i <= n; ++i) {
        lua_rawgeti(L, 2, i);
        if (!lua_isstring(L, -1)) {
            lua_pop(L, 1);
            return luaL_error(L, "fs.sha256_files: relPaths[%d] must be a string", static_cast<int>(i));
        }
        std::string rel = lua_tostring(L, -1);
        lua_pop(L, 1);
        if (!isSafeRelPath(rel)) {
            return luaL_error(L, "E_SANDBOX_VIOLATION: unsafe relative path in sha256_files: %s", rel.c_str());
        }
        rels.push_back(std::move(rel));
    }

    std::vector<std::string> hashes(rels.size());
    std::atomic<std::size_t> nextIdx{0};
    auto worker = [&]() {
        while (true) {
            std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
            if (idx >= rels.size()) break;
            fs::path fp = rootPath / fsPathFromUtf8(rels[idx]);
            auto u8 = fp.generic_u8string();
            std::string fullStr(reinterpret_cast<const char*>(u8.data()), u8.size());
            std::string hex;
            if (cachedSha256File(fullStr, hex)) {
                hashes[idx] = std::move(hex);
            }
        }
    };

    unsigned hw = std::thread::hardware_concurrency();
    std::size_t nThreads = (rels.size() >= 8)
        ? std::min<std::size_t>({ std::max<std::size_t>(static_cast<std::size_t>(hw ? hw : 4), static_cast<std::size_t>(16)), static_cast<std::size_t>(16), rels.size() })
        : 1;
    if (nThreads <= 1) {
        worker();
    } else {
        std::vector<std::thread> pool;
        pool.reserve(nThreads);
        for (std::size_t t = 0; t < nThreads; ++t) pool.emplace_back(worker);
        for (auto& th : pool) th.join();
    }

    lua_createtable(L, 0, static_cast<int>(rels.size()));
    for (std::size_t i = 0; i < rels.size(); ++i) {
        lua_pushlstring(L, rels[i].data(), rels[i].size());
        lua_pushlstring(L, hashes[i].data(), hashes[i].size());
        lua_rawset(L, -3);
    }
    return 1;
}

int l_read_files(lua_State* L) {
    const char* rootC = luaL_checkstring(L, 1);
    luaL_checktype(L, 2, LUA_TTABLE);
    assertFsGateAllowed("fs.read_files", rootC, false, false);
    std::string rootStr = stripTrailingSeparators(rootC);
    fs::path rootPath = fsPathFromUtf8(rootStr);

    lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, 2));
    std::vector<std::string> rels;
    rels.reserve(static_cast<std::size_t>(n > 0 ? n : 0));
    for (lua_Integer i = 1; i <= n; ++i) {
        lua_rawgeti(L, 2, i);
        if (!lua_isstring(L, -1)) {
            lua_pop(L, 1);
            return luaL_error(L, "fs.read_files: relPaths[%d] must be a string", static_cast<int>(i));
        }
        std::string rel = lua_tostring(L, -1);
        lua_pop(L, 1);
        if (!isSafeRelPath(rel)) {
            return luaL_error(L, "E_SANDBOX_VIOLATION: unsafe relative path in read_files: %s", rel.c_str());
        }
        rels.push_back(std::move(rel));
    }

    std::vector<std::string> contents(rels.size());
    std::vector<std::uint8_t> okFlags(rels.size(), 0);
    std::atomic<std::size_t> nextIdx{0};

    auto worker = [&]() {
        while (true) {
            std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
            if (idx >= rels.size()) break;
            fs::path fp = rootPath / fsPathFromUtf8(rels[idx]);
            auto u8 = fp.generic_u8string();
            std::string fullStr(reinterpret_cast<const char*>(u8.data()), u8.size());
            std::string buf;
            if (readFileMaybeImmutableCached(fullStr, buf)) {
                contents[idx] = std::move(buf);
                okFlags[idx] = 1;
            }
        }
    };

    std::size_t nThreads = (rels.size() >= 8)
        ? std::min<std::size_t>({ static_cast<std::size_t>(16), rels.size() })
        : 1;
    if (nThreads <= 1) {
        worker();
    } else {
        std::vector<std::thread> pool;
        pool.reserve(nThreads);
        for (std::size_t t = 0; t < nThreads; ++t) pool.emplace_back(worker);
        for (auto& th : pool) th.join();
    }

    lua_createtable(L, 0, static_cast<int>(rels.size()));
    for (std::size_t i = 0; i < rels.size(); ++i) {
        if (okFlags[i]) {
            lua_pushlstring(L, rels[i].data(), rels[i].size());
            lua_pushlstring(L, contents[i].data(), contents[i].size());
            lua_rawset(L, -3);
        }
    }
    return 1;
}

int l_hash_dir_trees(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    std::unordered_set<std::string> skipTopDirs;
    std::string stopSubdirMarker;
    if (lua_istable(L, 2)) {
        lua_getfield(L, 2, "skip_top_dirs");
        if (lua_istable(L, -1)) {
            lua_Integer sn = static_cast<lua_Integer>(lua_rawlen(L, -1));
            for (lua_Integer i = 1; i <= sn; ++i) {
                lua_rawgeti(L, -1, i);
                if (lua_isstring(L, -1)) skipTopDirs.insert(lua_tostring(L, -1));
                lua_pop(L, 1);
            }
        }
        lua_pop(L, 1);
        lua_getfield(L, 2, "stop_subdir_marker");
        if (lua_isstring(L, -1)) stopSubdirMarker = lua_tostring(L, -1);
        lua_pop(L, 1);
    }

    struct HashItem {
        std::string dir;
        std::string extraDir;
        std::string extraPrefix;
        std::vector<std::string> extraFiles;
    };

    lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, 1));
    std::vector<HashItem> items;
    items.reserve(static_cast<std::size_t>(n > 0 ? n : 0));
    for (lua_Integer i = 1; i <= n; ++i) {
        lua_rawgeti(L, 1, i);
        if (!lua_istable(L, -1)) {
            lua_pop(L, 1);
            return luaL_error(L, "fs.hash_dir_trees: items[%d] must be a table", static_cast<int>(i));
        }
        HashItem item;
        item.dir = optStr(L, -1, "dir");
        item.extraDir = optStr(L, -1, "extra_dir");
        item.extraPrefix = optStr(L, -1, "extra_prefix");
        lua_getfield(L, -1, "extra_files");
        if (lua_istable(L, -1)) {
            lua_Integer en = static_cast<lua_Integer>(lua_rawlen(L, -1));
            for (lua_Integer j = 1; j <= en; ++j) {
                lua_rawgeti(L, -1, j);
                if (lua_isstring(L, -1)) item.extraFiles.emplace_back(lua_tostring(L, -1));
                lua_pop(L, 1);
            }
        }
        lua_pop(L, 1);
        lua_pop(L, 1);

        if (!item.dir.empty()) assertFsGateAllowed("fs.hash_dir_trees:dir", item.dir, false, false);
        if (!item.extraDir.empty()) assertFsGateAllowed("fs.hash_dir_trees:extra_dir", item.extraDir, false, false);
        items.push_back(std::move(item));
    }

    std::vector<std::string> results(items.size());
    std::shared_mutex extraHashMu;
    std::unordered_map<std::string, std::pair<bool, std::string>> extraHashCache;
    std::atomic<std::size_t> nextIdx{0};

    auto hashOne = [&](const HashItem& item) -> std::string {
        std::vector<std::string> parts;
        auto walkSingle = [&](auto&& self, const fs::path& curDir, const std::string& relPrefix) -> void {
            std::error_code ec;
            std::vector<std::pair<std::string, bool>> entries;
            for (const auto& entry : fs::directory_iterator(curDir, ec)) {
                if (ec) break;
                auto u8 = entry.path().filename().u8string();
                std::string name(reinterpret_cast<const char*>(u8.data()), u8.size());
                if (relPrefix.empty() && skipTopDirs.find(name) != skipTopDirs.end()) continue;
                std::error_code dec;
                bool isDir = entry.is_directory(dec) && !dec;
                entries.emplace_back(std::move(name), isDir);
            }
            std::sort(entries.begin(), entries.end(), [](const auto& a, const auto& b) {
                return a.first < b.first;
            });
            for (const auto& kv : entries) {
                const std::string& name = kv.first;
                bool isDir = kv.second;
                fs::path full = curDir / fsPathFromUtf8(name);
                std::string rel = relPrefix.empty() ? name : (relPrefix + "/" + name);
                if (isDir) {
                    if (!stopSubdirMarker.empty()) {
                        std::error_code mec;
                        if (fs::is_regular_file(full / fsPathFromUtf8(stopSubdirMarker), mec) && !mec) {
                            continue;
                        }
                    }
                    self(self, full, rel);
                } else {
                    auto fu8 = full.generic_u8string();
                    std::string fullStr(reinterpret_cast<const char*>(fu8.data()), fu8.size());
                    std::string hex;
                    cachedSha256File(fullStr, hex);
                    parts.push_back(rel + ":" + hex);
                }
            }
        };

        if (!item.dir.empty()) {
            std::error_code ec;
            fs::path rootP = fsPathFromUtf8(stripTrailingSeparators(item.dir));
            if (fs::is_directory(rootP, ec) && !ec) {
                walkSingle(walkSingle, rootP, "");
            }
        }
        if (!item.extraDir.empty() && item.extraDir != item.dir && !item.extraFiles.empty()) {
            fs::path exRoot = fsPathFromUtf8(stripTrailingSeparators(item.extraDir));
            for (const auto& fname : item.extraFiles) {
                fs::path sp = exRoot / fsPathFromUtf8(fname);
                auto su8 = sp.generic_u8string();
                std::string spStr(reinterpret_cast<const char*>(su8.data()), su8.size());
                bool exists = false;
                std::string hex;
                bool hit = false;
                {
                    std::shared_lock<std::shared_mutex> lk(extraHashMu);
                    auto it = extraHashCache.find(spStr);
                    if (it != extraHashCache.end()) {
                        exists = it->second.first;
                        hex = it->second.second;
                        hit = true;
                    }
                }
                if (!hit) {
                    std::error_code ec;
                    if (fs::is_regular_file(sp, ec) && !ec) {
                        exists = true;
                        cachedSha256File(spStr, hex);
                    }
                    std::unique_lock<std::shared_mutex> lk(extraHashMu);
                    extraHashCache[spStr] = {exists, hex};
                }
                if (exists) {
                    parts.push_back(item.extraPrefix + fname + ":" + hex);
                }
            }
        }
        std::string joined;
        for (std::size_t i = 0; i < parts.size(); ++i) {
            if (i > 0) joined.push_back('\n');
            joined += parts[i];
        }
        std::string fullHash = Sha256::hashString(joined.data(), joined.size());
        return fullHash.size() >= 16 ? fullHash.substr(0, 16) : fullHash;
    };

    auto worker = [&]() {
        while (true) {
            std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
            if (idx >= items.size()) break;
            results[idx] = hashOne(items[idx]);
        }
    };

    std::size_t nThreads = (items.size() >= 4)
        ? std::min<std::size_t>({ static_cast<std::size_t>(16), items.size() })
        : 1;
    if (nThreads <= 1) {
        worker();
    } else {
        std::vector<std::thread> pool;
        pool.reserve(nThreads);
        for (std::size_t t = 0; t < nThreads; ++t) pool.emplace_back(worker);
        for (auto& th : pool) th.join();
    }

    lua_createtable(L, static_cast<int>(results.size()), 0);
    markAsArray(L, -1);
    for (std::size_t i = 0; i < results.size(); ++i) {
        lua_pushlstring(L, results[i].data(), results[i].size());
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

int l_scan_files_for_substrings(lua_State* L) {
    const char* rootC = luaL_checkstring(L, 1);
    luaL_checktype(L, 2, LUA_TTABLE);
    luaL_checktype(L, 3, LUA_TTABLE);
    assertFsGateAllowed("fs.scan_files_for_substrings", rootC, false, false);
    int64_t maxBytes = static_cast<int64_t>(luaL_optinteger(L, 4, 1048576));
    if (maxBytes <= 0) maxBytes = 1048576;
    const bool textOnly = (lua_gettop(L) >= 5 && lua_toboolean(L, 5) != 0);

    std::string rootStr = stripTrailingSeparators(rootC);
    fs::path rootPath = fsPathFromUtf8(rootStr);

    lua_Integer nFiles = static_cast<lua_Integer>(lua_rawlen(L, 2));
    std::vector<std::string> rels;
    rels.reserve(static_cast<std::size_t>(nFiles > 0 ? nFiles : 0));
    for (lua_Integer i = 1; i <= nFiles; ++i) {
        lua_rawgeti(L, 2, i);
        if (lua_isstring(L, -1)) {
            std::string rel = lua_tostring(L, -1);
            if (!isSafeRelPath(rel)) {
                lua_pop(L, 1);
                return luaL_error(L, "E_SANDBOX_VIOLATION: unsafe relative path in scan_files_for_substrings: %s", rel.c_str());
            }
            rels.push_back(std::move(rel));
        }
        lua_pop(L, 1);
    }

    lua_Integer nNeedles = static_cast<lua_Integer>(lua_rawlen(L, 3));
    std::vector<std::string> needles;
    needles.reserve(static_cast<std::size_t>(nNeedles > 0 ? nNeedles : 0));
    for (lua_Integer i = 1; i <= nNeedles; ++i) {
        lua_rawgeti(L, 3, i);
        if (lua_isstring(L, -1)) {
            std::string nd = lua_tostring(L, -1);
            if (!nd.empty()) needles.push_back(std::move(nd));
        }
        lua_pop(L, 1);
    }

    if (rels.empty() || needles.empty()) {
        lua_pushnil(L);
        return 1;
    }

    std::atomic<std::size_t> nextIdx{0};
    std::atomic<bool> found{false};
    std::mutex hitMu;
    std::string hitRel;
    std::string hitNeedle;

    auto worker = [&]() {
        std::string content;
        while (true) {
            if (found.load(std::memory_order_relaxed)) break;
            std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
            if (idx >= rels.size()) break;
            fs::path fp = rootPath / fsPathFromUtf8(rels[idx]);
            auto u8 = fp.generic_u8string();
            std::string fullStr(reinterpret_cast<const char*>(u8.data()), u8.size());
            std::FILE* f = openUtf8File(fullStr.c_str(), "rb");
            if (!f) continue;
            content.clear();
            char buf[8192];
            int64_t total = 0;
            bool isBinary = false;
            while (total < maxBytes) {
                std::size_t want = static_cast<std::size_t>(std::min<int64_t>(sizeof(buf), maxBytes - total));
                std::size_t got = std::fread(buf, 1, want, f);
                if (got == 0) break;
                if (textOnly && total == 0 && std::memchr(buf, '\0', got) != nullptr) {
                    isBinary = true;
                    break;
                }
                content.append(buf, got);
                total += static_cast<int64_t>(got);
            }
            std::fclose(f);
            if (isBinary) continue;
            for (const auto& nd : needles) {
                if (content.find(nd) != std::string::npos) {
                    found.store(true, std::memory_order_relaxed);
                    std::lock_guard<std::mutex> lk(hitMu);
                    if (hitRel.empty()) {
                        hitRel = rels[idx];
                        hitNeedle = nd;
                    }
                    break;
                }
            }
        }
    };

    std::size_t nThreads = (rels.size() >= 8)
        ? std::min<std::size_t>({ static_cast<std::size_t>(16), rels.size() })
        : 1;
    if (nThreads <= 1) {
        worker();
    } else {
        std::vector<std::thread> pool;
        pool.reserve(nThreads);
        for (std::size_t t = 0; t < nThreads; ++t) pool.emplace_back(worker);
        for (auto& th : pool) th.join();
    }

    if (found.load(std::memory_order_relaxed)) {
        lua_createtable(L, 0, 2);
        lua_pushlstring(L, hitRel.data(), hitRel.size());
        lua_setfield(L, -2, "path");
        lua_pushlstring(L, hitNeedle.data(), hitNeedle.size());
        lua_setfield(L, -2, "needle");
        return 1;
    }
    lua_pushnil(L);
    return 1;
}

int l_rename(lua_State* L) {
    const char* src = luaL_checkstring(L, 1);
    const char* dst = luaL_checkstring(L, 2);
    assertNotFormalRealMutation("fs.rename", dst);
    assertFsGateAllowed("fs.rename:src", src, true, true);
    assertFsGateAllowed("fs.rename:dst", dst, true, true);
    static const int kBackoffMs[] = {
        15, 25, 40, 60, 80, 100, 120, 150, 150, 150,
        200, 200, 200, 200, 200, 250, 250, 250, 250, 250,
        250, 250, 250, 250, 250, 250, 250, 250, 250, 250,
        250, 250
    };
    constexpr int kMaxRetries = static_cast<int>(sizeof(kBackoffMs) / sizeof(kBackoffMs[0]));
    std::string lastErr;
#if defined(_WIN32)
    std::wstring srcW = utf8ToWide(src);
    std::wstring dstW = utf8ToWide(dst);
    BOOL ok = FALSE;
    for (int attempt = 0; attempt <= kMaxRetries; ++attempt) {
        ok = MoveFileExW(srcW.c_str(), dstW.c_str(),
                         MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH);
        if (ok) break;
        DWORD err = GetLastError();
        lastErr = "Win32 error " + std::to_string(err);
        if ((err == ERROR_ACCESS_DENIED || err == ERROR_SHARING_VIOLATION) && attempt < kMaxRetries) {
            std::this_thread::sleep_for(std::chrono::milliseconds(kBackoffMs[attempt]));
            continue;
        }
        break;
    }
    invalidateFileCachesFor(src, true);
    invalidateFileCachesFor(dst, true);
    if (ok) {
        lua_pushboolean(L, 1);
        return 1;
    }
    lua_pushboolean(L, 0);
    lua_pushlstring(L, lastErr.data(), lastErr.size());
    return 2;
#else
    std::error_code ec;
    fs::path sp = fsPathFromUtf8(src);
    fs::path dp = fsPathFromUtf8(dst);
    for (int attempt = 0; attempt <= kMaxRetries; ++attempt) {
        ec.clear();
        fs::rename(sp, dp, ec);
        if (!ec) break;
        lastErr = ec.message();
        int ev = ec.value();
        if ((ev == EACCES || ev == EBUSY || ev == EPERM) && attempt < kMaxRetries) {
            std::this_thread::sleep_for(std::chrono::milliseconds(kBackoffMs[attempt]));
            continue;
        }
        break;
    }
    invalidateFileCachesFor(src, true);
    invalidateFileCachesFor(dst, true);
    if (!ec) {
        lua_pushboolean(L, 1);
        return 1;
    }
    lua_pushboolean(L, 0);
    lua_pushlstring(L, lastErr.data(), lastErr.size());
    return 2;
#endif
}

int l_fsync_file(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.fsync_file", path, true, false);
#if defined(_WIN32)
    std::wstring wp = utf8ToWide(path);
    HANDLE h = CreateFileW(wp.c_str(), GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
                           nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        lua_pushboolean(L, 0);
        return 1;
    }
    BOOL ok = FlushFileBuffers(h);
    CloseHandle(h);
    lua_pushboolean(L, ok ? 1 : 0);
    return 1;
#else
    int fd = ::open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        lua_pushboolean(L, 0);
        return 1;
    }
    int rc = ::fsync(fd);
    ::close(fd);
    lua_pushboolean(L, rc == 0 ? 1 : 0);
    return 1;
#endif
}

int l_fsync_dir(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.fsync_dir", path, true, false);
#if defined(_WIN32)
    (void)path;
    lua_pushboolean(L, 1);
    return 1;
#else
    int fd = ::open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (fd < 0) {
        lua_pushboolean(L, 0);
        return 1;
    }
    int rc = ::fsync(fd);
    ::close(fd);
    lua_pushboolean(L, (rc == 0 || errno == EINVAL || errno == EROFS) ? 1 : 0);
    return 1;
#endif
}

int l_readlink(lua_State* L) {
    std::string raw = stripTrailingSeparators(luaL_checkstring(L, 1));
    assertFsGateAllowed("fs.readlink", raw, false, true);
    std::error_code ec;
    fs::path target = fs::read_symlink(fsPathFromUtf8(raw), ec);
    if (ec) {
        lua_pushnil(L);
        return 1;
    }
    auto u8 = target.generic_u8string();
    lua_pushlstring(L, reinterpret_cast<const char*>(u8.data()), u8.size());
    return 1;
}

int l_stat(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.stat", path, false, false);
#if defined(_WIN32)
    struct _stat64 st {};
    std::wstring wp = utf8ToWide(path);
    int rc = wp.empty() ? ::_stat64(path, &st) : ::_wstat64(wp.c_str(), &st);
    if (rc != 0) {
        lua_pushnil(L);
        return 1;
    }
    lua_createtable(L, 0, 5);
    bool isDir = (st.st_mode & _S_IFDIR) != 0;
    bool isReg = (st.st_mode & _S_IFREG) != 0;
    lua_pushstring(L, isDir ? "dir" : (isReg ? "file" : "other"));
    lua_setfield(L, -2, "type");
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_size));
    lua_setfield(L, -2, "size");
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_mtime));
    lua_setfield(L, -2, "mtime");
    lua_pushinteger(L, isDir ? 0755 : 0644);
    lua_setfield(L, -2, "mode");
    lua_pushboolean(L, isReg ? 1 : 0);
    lua_setfield(L, -2, "executable");
    return 1;
#else
    struct stat st {};
    if (::stat(path, &st) != 0) {
        lua_pushnil(L);
        return 1;
    }
    lua_createtable(L, 0, 5);
    const char* typeStr = "other";
    if (S_ISREG(st.st_mode)) typeStr = "file";
    else if (S_ISDIR(st.st_mode)) typeStr = "dir";
    lua_pushstring(L, typeStr);
    lua_setfield(L, -2, "type");
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_size));
    lua_setfield(L, -2, "size");
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_mtime));
    lua_setfield(L, -2, "mtime");
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_mode & 07777));
    lua_setfield(L, -2, "mode");
    bool isExec = S_ISREG(st.st_mode) && ((st.st_mode & (S_IXUSR | S_IXGRP | S_IXOTH)) != 0);
    lua_pushboolean(L, isExec ? 1 : 0);
    lua_setfield(L, -2, "executable");
    return 1;
#endif
}

int l_lstat(lua_State* L) {
    std::string raw = stripTrailingSeparators(luaL_checkstring(L, 1));
    assertFsGateAllowed("fs.lstat", raw, false, true);
    const char* path = raw.c_str();
#if defined(_WIN32)
    std::wstring wp = utf8ToWide(path);
    WIN32_FILE_ATTRIBUTE_DATA attr{};
    if (!GetFileAttributesExW(wp.c_str(), GetFileExInfoStandard, &attr)) {
        lua_pushnil(L);
        return 1;
    }
    lua_createtable(L, 0, 5);
    bool isReparse = (attr.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
    bool isDir = (attr.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
    const char* typeStr = isReparse ? "symlink" : (isDir ? "dir" : "file");
    lua_pushstring(L, typeStr);
    lua_setfield(L, -2, "type");
    uint64_t sz = (static_cast<uint64_t>(attr.nFileSizeHigh) << 32) | attr.nFileSizeLow;
    lua_pushinteger(L, static_cast<lua_Integer>(sz));
    lua_setfield(L, -2, "size");
    ULARGE_INTEGER ft{};
    ft.LowPart = attr.ftLastWriteTime.dwLowDateTime;
    ft.HighPart = attr.ftLastWriteTime.dwHighDateTime;
    int64_t mtime = (ft.QuadPart >= 116444736000000000ULL)
                        ? static_cast<int64_t>((ft.QuadPart - 116444736000000000ULL) / 10000000ULL)
                        : 0;
    lua_pushinteger(L, static_cast<lua_Integer>(mtime));
    lua_setfield(L, -2, "mtime");
    lua_pushinteger(L, isDir ? 0755 : 0644);
    lua_setfield(L, -2, "mode");
    lua_pushboolean(L, (!isDir && !isReparse) ? 1 : 0);
    lua_setfield(L, -2, "executable");
    return 1;
#else
    struct stat st {};
    if (::lstat(path, &st) != 0) {
        lua_pushnil(L);
        return 1;
    }
    lua_createtable(L, 0, 5);
    const char* typeStr = "other";
    if (S_ISLNK(st.st_mode)) typeStr = "symlink";
    else if (S_ISREG(st.st_mode)) typeStr = "file";
    else if (S_ISDIR(st.st_mode)) typeStr = "dir";
    lua_pushstring(L, typeStr);
    lua_setfield(L, -2, "type");
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_size));
    lua_setfield(L, -2, "size");
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_mtime));
    lua_setfield(L, -2, "mtime");
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_mode & 07777));
    lua_setfield(L, -2, "mode");
    bool isExec = S_ISREG(st.st_mode) && ((st.st_mode & (S_IXUSR | S_IXGRP | S_IXOTH)) != 0);
    lua_pushboolean(L, isExec ? 1 : 0);
    lua_setfield(L, -2, "executable");
    return 1;
#endif
}

int l_is_executable(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.is_executable", path, false, false);
#if defined(_WIN32)
    std::error_code ec;
    bool r = fs::is_regular_file(fsPathFromUtf8(path), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
#else
    struct stat st {};
    bool ok = (::stat(path, &st) == 0) && S_ISREG(st.st_mode) && (::access(path, X_OK) == 0);
    lua_pushboolean(L, ok ? 1 : 0);
    return 1;
#endif
}

int l_walk_tree(lua_State* L) {
    const char* root = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.walk_tree", root, false, false);
    struct TreeItem {
        std::string rel;
        std::string type;
        int64_t size = 0;
        bool executable = false;
        std::string target;
    };
    std::vector<TreeItem> items;
    std::error_code ec;
    fs::path rootPath = fsPathFromUtf8(stripTrailingSeparators(root));
    fs::file_status rootSt = fs::symlink_status(rootPath, ec);
    if (!ec && fs::is_directory(rootSt) && !fs::is_symlink(rootSt)) {
        // Never follow directory symlinks!
        auto it = fs::recursive_directory_iterator(
            rootPath, fs::directory_options::skip_permission_denied, ec);
        for (; !ec && it != fs::recursive_directory_iterator(); it.increment(ec)) {
            std::error_code fec;
            fs::file_status st = fs::symlink_status(it->path(), fec);
            if (fec) continue;
            // Use lexically_relative (NOT fs::relative which calls weakly_canonical and
            // dereferences symlinks to their target path, causing `link.txt` -> `hello.txt`!).
            fs::path rel = it->path().lexically_relative(rootPath);
            if (rel.empty()) continue;
            auto u8 = rel.generic_u8string();
            TreeItem ti;
            ti.rel.assign(reinterpret_cast<const char*>(u8.data()), u8.size());
            if (fs::is_symlink(st)) {
                ti.type = "symlink";
                fs::path tgt = fs::read_symlink(it->path(), fec);
                if (!fec) {
                    auto tu8 = tgt.generic_u8string();
                    ti.target.assign(reinterpret_cast<const char*>(tu8.data()), tu8.size());
                }
            } else if (fs::is_directory(st)) {
                ti.type = "dir";
            } else if (fs::is_regular_file(st)) {
                ti.type = "file";
                auto sz = fs::file_size(it->path(), fec);
                ti.size = fec ? 0 : static_cast<int64_t>(sz);
#if defined(_WIN32)
                ti.executable = false;
#else
                auto perms = st.permissions();
                ti.executable = ((perms & (fs::perms::owner_exec | fs::perms::group_exec | fs::perms::others_exec)) != fs::perms::none);
#endif
            } else {
                continue;
            }
            items.push_back(std::move(ti));
        }
    }
    std::sort(items.begin(), items.end(), [](const TreeItem& a, const TreeItem& b) {
        return a.rel < b.rel;
    });
    lua_createtable(L, static_cast<int>(items.size()), 0);
    markAsArray(L, -1);
    for (std::size_t i = 0; i < items.size(); ++i) {
        lua_createtable(L, 0, 5);
        lua_pushlstring(L, items[i].rel.data(), items[i].rel.size());
        lua_setfield(L, -2, "path");
        lua_pushlstring(L, items[i].type.data(), items[i].type.size());
        lua_setfield(L, -2, "type");
        lua_pushinteger(L, static_cast<lua_Integer>(items[i].size));
        lua_setfield(L, -2, "size");
        lua_pushboolean(L, items[i].executable ? 1 : 0);
        lua_setfield(L, -2, "executable");
        if (items[i].type == "symlink") {
            lua_pushlstring(L, items[i].target.data(), items[i].target.size());
            lua_setfield(L, -2, "target");
        }
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

int l_chmod(lua_State* L) {
    std::string raw = stripTrailingSeparators(luaL_checkstring(L, 1));
    assertNotFormalRealMutation("fs.chmod", raw.c_str());
    assertFsGateAllowed("fs.chmod", raw, true, true);
    lua_Integer mode = luaL_checkinteger(L, 2);
#if defined(_WIN32)
    (void)raw;
    (void)mode;
    lua_pushboolean(L, 1);
    return 1;
#else
    // Never follow a symlink in chmod (avoid altering permissions of external symlink targets).
    struct stat st {};
    if (::lstat(raw.c_str(), &st) != 0 || S_ISLNK(st.st_mode)) {
        lua_pushboolean(L, 0);
        return 1;
    }
    lua_pushboolean(L, ::chmod(raw.c_str(), static_cast<mode_t>(mode)) == 0 ? 1 : 0);
    return 1;
#endif
}

int l_isdir(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.isdir", path, false, false);
    if (isFormalNoExecMode()) {
        lua_pushboolean(L, formalCachedPathType(path) == 2 ? 1 : 0);
        return 1;
    }
    std::error_code ec;
    bool r = fs::is_directory(fsPathFromUtf8(path), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_isfile(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.isfile", path, false, false);
    if (isFormalNoExecMode()) {
        lua_pushboolean(L, formalCachedPathType(path) == 1 ? 1 : 0);
        return 1;
    }
    std::error_code ec;
    bool r = fs::is_regular_file(fsPathFromUtf8(path), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_exists(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.exists", path, false, false);
    if (isFormalNoExecMode()) {
        lua_pushboolean(L, formalCachedPathType(path) != 0 ? 1 : 0);
        return 1;
    }
    std::error_code ec;
    bool r = fs::exists(fsPathFromUtf8(path), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_is_symlink(lua_State* L) {
    std::error_code ec;
    std::string raw = stripTrailingSeparators(luaL_checkstring(L, 1));
    assertFsGateAllowed("fs.is_symlink", raw, false, true);
    bool r = fs::is_symlink(fsPathFromUtf8(raw), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_listdir(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.listdir", path, false, false);
    std::vector<std::string> names;
    if (isFormalNoExecMode()) {
        std::string key(path);
        bool hit = false;
        {
            std::shared_lock<std::shared_mutex> lk(g_formalListdirMu);
            auto it = g_formalListdirCache.find(key);
            if (it != g_formalListdirCache.end()) {
                names = it->second;
                hit = true;
            }
        }
        if (!hit) {
            std::error_code ec;
            for (const auto& entry : fs::directory_iterator(fsPathFromUtf8(path), ec)) {
                if (ec) break;
                auto u8 = entry.path().filename().u8string();
                names.emplace_back(reinterpret_cast<const char*>(u8.data()), u8.size());
            }
            std::sort(names.begin(), names.end());
            std::unique_lock<std::shared_mutex> lk(g_formalListdirMu);
            if (g_formalListdirCache.size() > 16384) g_formalListdirCache.clear();
            g_formalListdirCache[key] = names;
        }
    } else {
        std::error_code ec;
        for (const auto& entry : fs::directory_iterator(fsPathFromUtf8(path), ec)) {
            if (ec) break;
            auto u8 = entry.path().filename().u8string();
            names.emplace_back(reinterpret_cast<const char*>(u8.data()), u8.size());
        }
        std::sort(names.begin(), names.end());
    }
    lua_createtable(L, static_cast<int>(names.size()), 0);
    markAsArray(L, -1);
    for (std::size_t i = 0; i < names.size(); ++i) {
        lua_pushlstring(L, names[i].data(), names[i].size());
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

int l_walk_files(lua_State* L) {
    std::string root = stripTrailingSeparators(luaL_checkstring(L, 1));
    assertFsGateAllowed("fs.walk_files", root, false, false);
    std::vector<std::string> files;
    std::error_code ec;
    fs::path rootPath = fsPathFromUtf8(root);
    fs::file_status rootSt = fs::symlink_status(rootPath, ec);
    if (!ec && fs::is_directory(rootSt) && !fs::is_symlink(rootSt)) {
        auto it = fs::recursive_directory_iterator(
            rootPath, fs::directory_options::skip_permission_denied, ec);
        for (; !ec && it != fs::recursive_directory_iterator(); it.increment(ec)) {
            std::error_code fec;
            fs::file_status est = fs::symlink_status(it->path(), fec);
            if (!fec && fs::is_regular_file(est) && !fs::is_symlink(est)) {
                fs::path rel = it->path().lexically_relative(rootPath);
                if (!rel.empty()) {
                    auto u8 = rel.generic_u8string();
                    files.emplace_back(reinterpret_cast<const char*>(u8.data()), u8.size());
                }
            }
        }
    }
    std::sort(files.begin(), files.end());
    lua_createtable(L, static_cast<int>(files.size()), 0);
    markAsArray(L, -1);
    for (std::size_t i = 0; i < files.size(); ++i) {
        lua_pushlstring(L, files[i].data(), files[i].size());
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

int l_cwd(lua_State* L) {
    std::error_code ec;
    fs::path p = fs::current_path(ec);
    std::string s = ".";
    if (!ec) {
        auto u8 = p.generic_u8string();
        s.assign(reinterpret_cast<const char*>(u8.data()), u8.size());
    }
    lua_pushlstring(L, s.data(), s.size());
    return 1;
}

int l_realpath(lua_State* L) {
    std::string p = luaL_checkstring(L, 1);
    assertNotForbiddenHostPath("fs.realpath", p);
    std::string out;
    if (isFormalNoExecMode()) {
        bool hit = false;
        {
            std::shared_lock<std::shared_mutex> lk(g_formalRealpathMu);
            auto it = g_formalRealpathCache.find(p);
            if (it != g_formalRealpathCache.end()) {
                out = it->second;
                hit = true;
            }
        }
        if (!hit) {
            out = fastCanonicalizeFsPath(p, false);
            if (out.empty()) out = p;
            std::unique_lock<std::shared_mutex> lk(g_formalRealpathMu);
            if (g_formalRealpathCache.size() > 32768) g_formalRealpathCache.clear();
            g_formalRealpathCache[p] = out;
        }
    } else {
        out = fastCanonicalizeFsPath(p, false);
        if (out.empty()) out = p;
    }
    assertNotForbiddenHostPath("fs.realpath", out);
    lua_pushlstring(L, out.data(), out.size());
    return 1;
}

int l_symlink(lua_State* L) {
    std::string target = luaL_checkstring(L, 1);
    std::string link = stripTrailingSeparators(luaL_checkstring(L, 2));
    assertNotFormalRealMutation("fs.symlink", link.c_str());
    assertNotForbiddenHostPath("fs.symlink:target", target);
    assertFsGateAllowed("fs.symlink:link", link, true, true);
    std::error_code ec;
    fs::path targetP = fsPathFromUtf8(target);
    fs::path linkP = fsPathFromUtf8(link);
    fs::remove(linkP, ec);
    ec.clear();
    fs::create_symlink(targetP, linkP, ec);
#if defined(_WIN32)
    // Non-admin Windows fallback: hard-link or copy regular file when symlink fails.
    if (ec) {
        fs::path resolvedTarget = targetP.is_absolute()
            ? targetP
            : (linkP.parent_path() / targetP);
        std::error_code fec;
        if (fs::is_regular_file(resolvedTarget, fec) && !fec) {
            ec.clear();
            fs::create_hard_link(resolvedTarget, linkP, ec);
            if (ec) {
                ec.clear();
                fs::copy_file(resolvedTarget, linkP, fs::copy_options::overwrite_existing, ec);
            }
        }
    }
#endif
    lua_pushboolean(L, ec ? 0 : 1);
    return 1;
}

int l_getenv(lua_State* L) {
    const char* name = luaL_checkstring(L, 1);
    const char* value = std::getenv(name);
    if (value) lua_pushstring(L, value);
    else lua_pushnil(L);
    return 1;
}

int l_sha256_str(lua_State* L) {
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 1, &len);
    std::string hex = Sha256::hashString(data, len);
    lua_pushlstring(L, hex.data(), hex.size());
    return 1;
}

int l_sha256_file(lua_State* L) {
    std::string path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.sha256_file", path, false, false);
    std::string hex;
    if (!cachedSha256File(path, hex)) {
        lua_pushnil(L);
        lua_pushfstring(L, "cannot hash %s", path.c_str());
        return 2;
    }
    lua_pushlstring(L, hex.data(), hex.size());
    return 1;
}

// ---------------------------------------------------------------- YAML ------

bool parseStrictInteger(const std::string& s, lua_Integer& out) {
    if (s.empty()) return false;
    std::size_t i = 0;
    if (s[0] == '-' || s[0] == '+') i = 1;
    if (i >= s.size()) return false;
    if (s[i] == '0' && i + 1 < s.size()) return false;
    for (; i < s.size(); ++i) {
        if (s[i] < '0' || s[i] > '9') return false;
    }
    char* end = nullptr;
    errno = 0;
    long long v = std::strtoll(s.c_str(), &end, 10);
    if (errno == ERANGE || !end || *end != '\0') return false;
    if (v < static_cast<long long>(std::numeric_limits<lua_Integer>::min()) ||
        v > static_cast<long long>(std::numeric_limits<lua_Integer>::max())) {
        return false;
    }
    out = static_cast<lua_Integer>(v);
    return true;
}

bool parseStrictFloat(const std::string& s, double& out) {
    if (s.empty()) return false;
    std::size_t i = 0;
    if (s[0] == '-' || s[0] == '+') i = 1;
    if (i >= s.size() || s[i] < '0' || s[i] > '9') return false;
    bool hasDot = false;
    bool hasExp = false;
    for (; i < s.size(); ++i) {
        char c = s[i];
        if (c >= '0' && c <= '9') continue;
        if (c == '.' && !hasDot && !hasExp) { hasDot = true; continue; }
        if ((c == 'e' || c == 'E') && !hasExp) {
            hasExp = true;
            if (i + 1 < s.size() && (s[i + 1] == '+' || s[i + 1] == '-')) ++i;
            if (i + 1 >= s.size() || s[i + 1] < '0' || s[i + 1] > '9') return false;
            continue;
        }
        return false;
    }
    if (!hasDot && !hasExp) return false;
    char* end = nullptr;
    errno = 0;
    double v = std::strtod(s.c_str(), &end);
    if (errno == ERANGE || !end || *end != '\0' || !std::isfinite(v)) return false;
    out = v;
    return true;
}

bool pushYaml(lua_State* L, const YAML::Node& node, bool inSequence, int depth, std::string& err) {
    if (depth > 128) { err = "YAML nesting depth exceeded"; return false; }
    if (!lua_checkstack(L, 8)) { err = "yaml_parse stack overflow"; return false; }
    if (!node || node.IsNull()) {
        if (inSequence) pushJsonNull(L);
        else lua_pushnil(L);
        return true;
    }
    if (node.IsSequence()) {
        lua_createtable(L, static_cast<int>(node.size()), 0);
        markAsArray(L, -1);
        for (std::size_t i = 0; i < node.size(); ++i) {
            if (!pushYaml(L, node[i], true, depth + 1, err)) { lua_pop(L, 1); return false; }
            lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
        }
        return true;
    }
    if (node.IsMap()) {
        lua_createtable(L, 0, static_cast<int>(node.size()));
        std::unordered_set<std::string> seenKeys;
        for (auto it = node.begin(); it != node.end(); ++it) {
            if (!it->first.IsScalar()) {
                lua_pop(L, 1);
                err = "non-scalar YAML map key is forbidden";
                return false;
            }
            std::string key = it->first.Scalar();
            if (!isValidUtf8(key.data(), key.size())) {
                lua_pop(L, 1);
                err = "invalid UTF-8 YAML map key";
                return false;
            }
            if (!seenKeys.insert(key).second) {
                lua_pop(L, 1);
                err = "duplicate YAML map key '" + key + "'";
                return false;
            }
            lua_pushlstring(L, key.data(), key.size());
            if (!pushYaml(L, it->second, false, depth + 1, err)) { lua_pop(L, 2); return false; }
            lua_rawset(L, -3);
        }
        return true;
    }
    std::string s = node.Scalar();
    if (!isValidUtf8(s.data(), s.size())) {
        err = "invalid UTF-8 YAML scalar string";
        return false;
    }
    // Quoted scalars (`!`) and explicit string tags (`!!str` / `tag:yaml.org,2002:str`) MUST stay strings.
    const std::string tag = node.Tag();
    if (tag == "!" || tag == "!!str" || tag == "tag:yaml.org,2002:str") {
        lua_pushlstring(L, s.data(), s.size());
        return true;
    }
    if (s == "true" || s == "True" || s == "TRUE") {
        lua_pushboolean(L, 1);
    } else if (s == "false" || s == "False" || s == "FALSE") {
        lua_pushboolean(L, 0);
    } else if (s == "null" || s == "Null" || s == "NULL" || s == "~") {
        if (inSequence) pushJsonNull(L);
        else lua_pushnil(L);
    } else {
        lua_Integer iv = 0;
        double dv = 0;
        if (parseStrictInteger(s, iv)) lua_pushinteger(L, iv);
        else if (parseStrictFloat(s, dv)) lua_pushnumber(L, dv);
        else lua_pushlstring(L, s.data(), s.size());
    }
    return true;
}

int l_yaml_parse(lua_State* L) {
    std::size_t len = 0;
    const char* text = luaL_checklstring(L, 1, &len);
    char errBuf[512] = {0};
    bool ok = false;
    {
        try {
            YAML::Node root = YAML::Load(std::string(text, len));
            std::string err;
            ok = pushYaml(L, root, false, 0, err);
            if (!ok) std::snprintf(errBuf, sizeof(errBuf), "YAML parse error: %s", err.c_str());
        } catch (const YAML::Exception& e) {
            std::snprintf(errBuf, sizeof(errBuf), "YAML parse error: %s", e.what());
        }
    }
    if (!ok) return luaL_error(L, "%s", errBuf);
    return 1;
}

int l_yaml_parse_file(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertFsGateAllowed("fs.yaml_parse_file", path, false, false);
    char errBuf[512] = {0};
    bool ok = false;
    {
        try {
            std::string content;
            if (!readFileMaybeImmutableCached(path, content)) {
                std::snprintf(errBuf, sizeof(errBuf), "YAML parse error (%s): cannot read file", path);
            } else {
                YAML::Node root = YAML::Load(content);
                std::string err;
                ok = pushYaml(L, root, false, 0, err);
                if (!ok) std::snprintf(errBuf, sizeof(errBuf), "YAML parse error (%s): %s", path, err.c_str());
            }
        } catch (const YAML::Exception& e) {
            std::snprintf(errBuf, sizeof(errBuf), "YAML parse error (%s): %s", path, e.what());
        }
    }
    if (!ok) return luaL_error(L, "%s", errBuf);
    return 1;
}

// ---------------------------------------------------------------- host facts -

// Minimal compile-time bootstrap hints ONLY (authoritative OS/Arch/ABI identity
// is always resolved dynamically by installed plugins/os/* & plugins/arch/* via `uname()`).
int l_arch(lua_State* L) {
#if defined(__x86_64__) || defined(_M_X64)
    lua_pushliteral(L, "x86_64");
#elif defined(__aarch64__) || defined(_M_ARM64)
    lua_pushliteral(L, "aarch64");
#elif defined(__powerpc64__) || defined(__ppc64__)
#if defined(__BYTE_ORDER__) && (__BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__)
    lua_pushliteral(L, "ppc64le");
#else
    lua_pushliteral(L, "ppc64");
#endif
#elif defined(__riscv) && (__riscv_xlen == 64)
    lua_pushliteral(L, "riscv64");
#elif defined(__riscv) && (__riscv_xlen == 32)
    lua_pushliteral(L, "riscv32");
#elif defined(__loongarch64)
    lua_pushliteral(L, "loongarch64");
#elif defined(__s390x__)
    lua_pushliteral(L, "s390x");
#elif defined(__arm__) || defined(_M_ARM)
    lua_pushliteral(L, "arm");
#elif defined(__i386__) || defined(_M_IX86)
    lua_pushliteral(L, "i386");
#else
    lua_pushliteral(L, "unknown");
#endif
    return 1;
}

int l_os(lua_State* L) {
#if defined(__ANDROID__)
    lua_pushliteral(L, "android");
#elif defined(__APPLE__)
    lua_pushliteral(L, "macos");
#elif defined(_WIN32)
    lua_pushliteral(L, "windows");
#elif defined(__FreeBSD__)
    lua_pushliteral(L, "freebsd");
#elif defined(__OpenBSD__)
    lua_pushliteral(L, "openbsd");
#elif defined(__NetBSD__)
    lua_pushliteral(L, "netbsd");
#elif defined(__linux__)
    lua_pushliteral(L, "linux");
#else
    lua_pushliteral(L, "unknown");
#endif
    return 1;
}

int l_uname(lua_State* L) {
    lua_createtable(L, 0, 5);
#if defined(_WIN32)
    lua_pushliteral(L, "Windows");
    lua_setfield(L, -2, "sysname");
    SYSTEM_INFO si{};
    GetNativeSystemInfo(&si);
    const char* mach = "unknown";
    switch (si.wProcessorArchitecture) {
        case PROCESSOR_ARCHITECTURE_AMD64: mach = "x86_64"; break;
        case PROCESSOR_ARCHITECTURE_ARM64: mach = "aarch64"; break;
        case PROCESSOR_ARCHITECTURE_INTEL: mach = "i386"; break;
        case PROCESSOR_ARCHITECTURE_ARM: mach = "arm"; break;
    }
    lua_pushstring(L, mach);
    lua_setfield(L, -2, "machine");
    lua_pushinteger(L, static_cast<lua_Integer>(si.dwPageSize));
    lua_setfield(L, -2, "page_size");
    lua_pushliteral(L, "");
    lua_setfield(L, -2, "release");
    lua_pushliteral(L, "");
    lua_setfield(L, -2, "version");
#else
    struct utsname u {};
    if (::uname(&u) == 0) {
        lua_pushstring(L, u.sysname);
        lua_setfield(L, -2, "sysname");
        lua_pushstring(L, u.release);
        lua_setfield(L, -2, "release");
        lua_pushstring(L, u.version);
        lua_setfield(L, -2, "version");
        lua_pushstring(L, u.machine);
        lua_setfield(L, -2, "machine");
    }
    long ps = ::sysconf(_SC_PAGESIZE);
    if (ps > 0) {
        lua_pushinteger(L, static_cast<lua_Integer>(ps));
        lua_setfield(L, -2, "page_size");
    }
#endif
    return 1;
}

int l_path_sep(lua_State* L) {
#if defined(_WIN32)
    lua_pushliteral(L, ";");
#else
    lua_pushliteral(L, ":");
#endif
    return 1;
}

int l_host_id(lua_State* L) {
    std::string osName;
#if defined(__ANDROID__)
    osName = "android";
#elif defined(__APPLE__)
    osName = "macos";
#elif defined(_WIN32)
    osName = "windows";
#elif defined(__FreeBSD__)
    osName = "freebsd";
#elif defined(__OpenBSD__)
    osName = "openbsd";
#elif defined(__NetBSD__)
    osName = "netbsd";
#elif defined(__linux__)
    osName = "linux";
#else
    osName = "unknown";
#endif
    std::string archName;
#if defined(__x86_64__) || defined(_M_X64)
    archName = "x86_64";
#elif defined(__aarch64__) || defined(_M_ARM64)
    archName = "aarch64";
#elif defined(__powerpc64__) || defined(__ppc64__)
#if defined(__BYTE_ORDER__) && (__BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__)
    archName = "ppc64le";
#else
    archName = "ppc64";
#endif
#elif defined(__riscv) && (__riscv_xlen == 64)
    archName = "riscv64";
#elif defined(__riscv) && (__riscv_xlen == 32)
    archName = "riscv32";
#elif defined(__loongarch64)
    archName = "loongarch64";
#elif defined(__s390x__)
    archName = "s390x";
#elif defined(__arm__) || defined(_M_ARM)
    archName = "arm";
#elif defined(__i386__) || defined(_M_IX86)
    archName = "i386";
#else
    archName = "unknown";
#endif
    auto trimStr = [](std::string s) {
        while (!s.empty() && (s.back() == '\n' || s.back() == '\r' || s.back() == ' ' || s.back() == '\t')) s.pop_back();
        std::size_t i = 0;
        while (i < s.size() && (s[i] == ' ' || s[i] == '\t' || s[i] == '\r' || s[i] == '\n')) ++i;
        return s.substr(i);
    };
    std::string host;
    std::string mid;
#if defined(_WIN32)
    char compBuf[256] = {0};
    DWORD compSz = sizeof(compBuf);
    if (GetComputerNameA(compBuf, &compSz) && compSz > 0) {
        host.assign(compBuf, compSz);
    } else if (const char* envH = std::getenv("COMPUTERNAME")) {
        host = envH;
    }
#else
    struct utsname u {};
    if (::uname(&u) == 0 && u.nodename[0] != '\0') {
        host = u.nodename;
    }
    if (host.empty()) {
        if (const char* envH = std::getenv("HOSTNAME")) host = envH;
    }
    auto readSmall = [&](const char* p) -> std::string {
        std::FILE* fp = std::fopen(p, "rb");
        if (!fp) return "";
        char buf[128] = {0};
        std::size_t n = std::fread(buf, 1, sizeof(buf) - 1, fp);
        std::fclose(fp);
        return trimStr(std::string(buf, n));
    };
    if (host.empty()) host = readSmall("/etc/hostname");
    mid = readSmall("/etc/machine-id");
    if (mid.size() > 12) mid.resize(12);
#endif
    std::string out = osName + ":" + archName;
    if (!host.empty()) out += ":" + host;
    if (!mid.empty()) out += ":" + mid;
    lua_pushlstring(L, out.data(), out.size());
    return 1;
}

int l_fs_gate_add_forbidden_dir(lua_State* L) {
    const char* p = luaL_checkstring(L, 1);
    fsGateAddForbiddenDir(p ? std::string(p) : std::string());
    return 0;
}

int l_nproc(lua_State* L) {
    unsigned int n = std::thread::hardware_concurrency();
    lua_pushinteger(L, n == 0 ? 1 : static_cast<lua_Integer>(n));
    return 1;
}

int l_pid(lua_State* L) {
#if defined(_WIN32)
    lua_pushinteger(L, static_cast<lua_Integer>(GetCurrentProcessId()));
#else
    lua_pushinteger(L, static_cast<lua_Integer>(::getpid()));
#endif
    return 1;
}

int l_log(lua_State* L) {
    const char* level = luaL_optstring(L, 1, "info");
    const char* msg = luaL_optstring(L, 2, "");
    FILE* out = std::strcmp(level, "error") == 0 ? stderr : stdout;
    std::lock_guard<std::mutex> lock(g_logMutex);
    clearTtyTraceLineUnderLogMutex();
    std::fprintf(out, "[gcpkg:%s] %s\n", level, msg);
    std::fflush(out);
    return 0;
}

int l_cpu_usage(lua_State* L) {
    CpuUsageSnapshot snap;
    {
        std::lock_guard<std::mutex> lk(g_trace.mu);
        snap = computeCpuUsageLocked();
    }
    lua_createtable(L, 0, 6);
    lua_pushnumber(L, snap.treeCpuPct);
    lua_setfield(L, -2, "tree_cpu_pct");
    lua_pushnumber(L, snap.selfCpuPct);
    lua_setfield(L, -2, "self_cpu_pct");
    lua_pushnumber(L, snap.childCpuPct);
    lua_setfield(L, -2, "child_cpu_pct");
    lua_pushinteger(L, snap.liveChildren);
    lua_setfield(L, -2, "live_children");
    lua_pushnumber(L, snap.rssMb);
    lua_setfield(L, -2, "rss_mb");
    lua_pushinteger(L, static_cast<lua_Integer>(snap.uptimeMs));
    lua_setfield(L, -2, "uptime_ms");
    return 1;
}

int l_trace_configure(lua_State* L) {
    RuntimeConfig* c = configOf(L);
    bool en = lua_toboolean(L, 1) != 0;
    int intervalMs = static_cast<int>(luaL_optinteger(L, 2, 1000));
    bool verbosePhases = lua_toboolean(L, 3) != 0;
    const char* jsonl = luaL_optstring(L, 4, "");
    if (jsonl && *jsonl) assertFsGateAllowed("trace.jsonl", jsonl, true, false);
    c->trace.store(en, std::memory_order_relaxed);
    c->traceIntervalMs.store(intervalMs, std::memory_order_relaxed);
    {
        std::lock_guard<std::mutex> lk(g_trace.mu);
        g_trace.enabled = en;
        g_trace.verbosePhases = verbosePhases;
        g_trace.intervalMs = std::max(200, std::min(10000, intervalMs));
        if (jsonl && *jsonl) g_trace.jsonlPath = jsonl;
        if (g_trace.startMs == 0) g_trace.startMs = steadyNowMs();
    }
    if (en) {
        startTraceMonitor(intervalMs);
    } else {
        stopTraceMonitor();
    }
    return 0;
}

int l_trace_is_enabled(lua_State* L) {
    std::lock_guard<std::mutex> lk(g_trace.mu);
    lua_pushboolean(L, g_trace.enabled ? 1 : 0);
    return 1;
}

int l_trace_start(lua_State* L) {
    std::string slot = luaL_checkstring(L, 1);
    std::string node = luaL_checkstring(L, 2);
    std::string phase = luaL_optstring(L, 3, "run");
    std::string detail = luaL_optstring(L, 4, "");
    int64_t nowMs = steadyNowMs();
    std::lock_guard<std::mutex> lk(g_trace.mu);
    if (g_trace.startMs == 0) g_trace.startMs = nowMs;
    g_trace.slots[slot] = ActiveTraceSlot{node, phase, detail, nowMs, nowMs};
    g_trace.threadSlot[std::this_thread::get_id()] = slot;
    return 0;
}

int l_trace_phase(lua_State* L) {
    std::string slot = luaL_checkstring(L, 1);
    std::string phase = luaL_checkstring(L, 2);
    std::string detail = luaL_optstring(L, 3, "");
    int64_t nowMs = steadyNowMs();
    std::string prevPhase;
    std::string nodeName;
    int64_t prevDurMs = 0;
    bool logVerbose = false;
    {
        std::lock_guard<std::mutex> lk(g_trace.mu);
        auto it = g_trace.slots.find(slot);
        if (it != g_trace.slots.end()) {
            prevPhase = it->second.phase;
            nodeName = it->second.node;
            prevDurMs = std::max<int64_t>(0, nowMs - it->second.phaseStartedMs);
            it->second.phase = phase;
            it->second.detail = detail;
            it->second.phaseStartedMs = nowMs;
            logVerbose = g_trace.enabled && g_trace.verbosePhases;
            if (!g_trace.jsonlPath.empty() && !prevPhase.empty()) {
                char jbuf[512];
                std::snprintf(jbuf, sizeof(jbuf),
                    "{\"ts_ms\":%lld,\"event\":\"phase\",\"node\":\"%s\",\"phase\":\"%s\",\"duration_ms\":%lld}",
                    static_cast<long long>(nowMs - g_trace.startMs),
                    jsonEsc(nodeName).c_str(), jsonEsc(prevPhase).c_str(),
                    static_cast<long long>(prevDurMs));
                appendTraceJsonlLocked(jbuf);
            }
        }
    }
    if (logVerbose && !prevPhase.empty()) {
        std::lock_guard<std::mutex> lk(g_logMutex);
        clearTtyTraceLineUnderLogMutex();
        std::fprintf(stderr, "[gcpkg:trace]   %s phase=%s (%lldms) -> %s%s\n",
            nodeName.c_str(), prevPhase.c_str(), static_cast<long long>(prevDurMs),
            phase.c_str(), detail.empty() ? "" : (" [" + detail + "]").c_str());
        std::fflush(stderr);
    }
    return 0;
}

int l_trace_detail(lua_State* L) {
    std::string detail = luaL_optstring(L, 1, "");
    std::lock_guard<std::mutex> lk(g_trace.mu);
    auto tit = g_trace.threadSlot.find(std::this_thread::get_id());
    if (tit != g_trace.threadSlot.end()) {
        auto sit = g_trace.slots.find(tit->second);
        if (sit != g_trace.slots.end()) {
            sit->second.detail = detail;
        }
    }
    return 0;
}

int l_trace_end(lua_State* L) {
    std::string slot = luaL_checkstring(L, 1);
    std::string status = luaL_optstring(L, 2, "ok");
    int64_t nowMs = steadyNowMs();
    int64_t totalMs = 0;
    int64_t lastPhaseMs = 0;
    std::string nodeName;
    std::string lastPhase;
    {
        std::lock_guard<std::mutex> lk(g_trace.mu);
        auto it = g_trace.slots.find(slot);
        if (it != g_trace.slots.end()) {
            nodeName = it->second.node;
            lastPhase = it->second.phase;
            totalMs = std::max<int64_t>(0, nowMs - it->second.startedMs);
            lastPhaseMs = std::max<int64_t>(0, nowMs - it->second.phaseStartedMs);
            if (!g_trace.jsonlPath.empty()) {
                char jbuf[512];
                std::snprintf(jbuf, sizeof(jbuf),
                    "{\"ts_ms\":%lld,\"event\":\"step_end\",\"node\":\"%s\",\"phase\":\"%s\",\"status\":\"%s\",\"duration_ms\":%lld}",
                    static_cast<long long>(nowMs - g_trace.startMs),
                    jsonEsc(nodeName).c_str(), jsonEsc(lastPhase).c_str(), jsonEsc(status).c_str(),
                    static_cast<long long>(totalMs));
                appendTraceJsonlLocked(jbuf);
            }
            g_trace.slots.erase(it);
        }
        auto tit = g_trace.threadSlot.find(std::this_thread::get_id());
        if (tit != g_trace.threadSlot.end() && tit->second == slot) {
            g_trace.threadSlot.erase(tit);
        }
    }
    lua_pushinteger(L, static_cast<lua_Integer>(totalMs));
    lua_pushinteger(L, static_cast<lua_Integer>(lastPhaseMs));
    return 2;
}

int l_trace_progress(lua_State* L) {
    int done = static_cast<int>(luaL_optinteger(L, 1, 0));
    int total = static_cast<int>(luaL_optinteger(L, 2, 0));
    std::lock_guard<std::mutex> lk(g_trace.mu);
    if (done >= 0) g_trace.doneCount = done;
    if (total >= 0) g_trace.totalCount = total;
    return 0;
}

int l_trace_inc_done(lua_State* L) {
    std::lock_guard<std::mutex> lk(g_trace.mu);
    g_trace.doneCount++;
    lua_pushinteger(L, g_trace.doneCount);
    return 1;
}

int l_set_verbose(lua_State* L) {
    configOf(L)->verbose.store(lua_toboolean(L, 1) != 0, std::memory_order_relaxed);
    return 0;
}

int l_roots(lua_State* L) {
    auto roots = configOf(L)->snapshotRoots();
    lua_createtable(L, static_cast<int>(roots.size()), 0);
    for (std::size_t i = 0; i < roots.size(); ++i) {
        lua_pushlstring(L, roots[i].data(), roots[i].size());
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

int l_add_root(lua_State* L) {
    configOf(L)->prependRoot(luaL_checkstring(L, 1));
    return 0;
}

int l_share(lua_State* L) {
    const auto& s = configOf(L)->share;
    lua_pushlstring(L, s.data(), s.size());
    return 1;
}

int l_lua_root(lua_State* L) {
    std::string p = configOf(L)->share + "/lua";
    lua_pushlstring(L, p.data(), p.size());
    return 1;
}

int l_exe(lua_State* L) {
    const auto& s = configOf(L)->exe;
    lua_pushlstring(L, s.data(), s.size());
    return 1;
}

// ---------------------------------------------------------------- loaders ---

bool callChunkWithEnv(lua_State* L, const std::string& path, int envIdx) {
    envIdx = lua_absindex(L, envIdx);
    std::string content;
    if (!readFileMaybeImmutableCached(path, content)) {
        lua_pushfstring(L, "cannot open %s", path.c_str());
        return false;
    }
    // Match luaL_loadfilex semantics: strip optional UTF-8 BOM and initial `#!` shebang line.
    std::size_t off = 0;
    if (content.size() >= 3 &&
        static_cast<unsigned char>(content[0]) == 0xEF &&
        static_cast<unsigned char>(content[1]) == 0xBB &&
        static_cast<unsigned char>(content[2]) == 0xBF) {
        off = 3;
    }
    if (content.size() >= off + 2 && content[off] == '#' && content[off + 1] == '!') {
        std::size_t nl = content.find('\n', off);
        off = (nl == std::string::npos) ? content.size() : nl;
    }
    std::string chunkName = "@" + path;
    // Strictly enforce text-only mode "t" to forbid untrusted binary Lua bytecode chunks.
    if (luaL_loadbufferx(L, content.data() + off, content.size() - off, chunkName.c_str(), "t") != LUA_OK) {
        return false;
    }
    lua_pushvalue(L, envIdx);
    const char* up = lua_setupvalue(L, -2, 1);
    if (!up || std::strcmp(up, "_ENV") != 0) {
        lua_pop(L, 1);
    }
    return lua_pcall(L, 0, 1, 0) == LUA_OK;
}

bool callChunk(lua_State* L, const std::string& path) {
    pushEnv(L);
    int envIdx = lua_absindex(L, -1);
    bool ok = callChunkWithEnv(L, path, envIdx);
    lua_remove(L, envIdx);
    return ok;
}

int l_require(lua_State* L) {
    RuntimeConfig* c = configOf(L);
    const char* nameCStr = luaL_checkstring(L, 1);

    pushLoaded(L);
    lua_getfield(L, -1, nameCStr);
    if (!lua_isnil(L, -1)) {
        lua_remove(L, -2);
        return 1;
    }
    lua_pop(L, 2);

    bool chunkFailed = false;
    bool notFound = false;
    {
        std::string name(nameCStr);
        // Reject path-traversal or filesystem-separator module names in `require()`.
        if (name.empty() || name.find('/') != std::string::npos || name.find('\\') != std::string::npos ||
            name.front() == '.' || name.back() == '.' || name.find("..") != std::string::npos) {
            std::string msg = "E_SANDBOX_VIOLATION: invalid module name '" + name + "'";
            lua_pushlstring(L, msg.data(), msg.size());
            notFound = true;
        } else {
        std::string rel = name;
        std::replace(rel.begin(), rel.end(), '.', '/');
        auto roots = c->snapshotRoots();
        std::vector<std::string> tried;
        bool loaded = false;
        for (const auto& root : roots) {
            std::string candidates[2] = {
                root + "/" + rel + ".lua",
                root + "/" + rel + "/init.lua",
            };
            for (const auto& cand : candidates) {
                tried.push_back(cand);
                std::error_code ec;
                if (!fs::is_regular_file(fsPathFromUtf8(cand), ec) || ec) continue;
                if (!callChunk(L, cand)) {
                    chunkFailed = true;
                    break;
                }
                if (lua_isnil(L, -1)) {
                    lua_pop(L, 1);
                    lua_pushboolean(L, 1);
                }
                pushLoaded(L);
                lua_pushvalue(L, -2);
                lua_setfield(L, -2, name.c_str());
                lua_pop(L, 1);
                loaded = true;
                break;
            }
            if (loaded || chunkFailed) break;
        }
        if (!loaded && !chunkFailed) {
            std::string msg = "module '" + name + "' not found. Searched:\n  ";
            for (const auto& p : tried) msg += p + "\n  ";
            lua_pushlstring(L, msg.data(), msg.size());
            notFound = true;
        }
        }
    }
    if (chunkFailed || notFound) return lua_error(L);
    return 1;
}

int l_loadchunk(lua_State* L) {
    const char* pathCStr = luaL_checkstring(L, 1);
    assertFsGateAllowed("sys.loadchunk", pathCStr, false, false);
    bool ok = false;
    {
        std::string path(pathCStr);
        ok = callChunk(L, path);
    }
    if (!ok) return lua_error(L);
    return 1;
}

// Sealed sandbox chunk loader: runs `path` with an explicit caller-supplied `_ENV` table
// (which does NOT contain `gcpkg.sys`!). Used by `lua/gcpkg/sandbox.lua` for ALL ports/plugins.
int l_loadchunk_env(lua_State* L) {
    const char* pathCStr = luaL_checkstring(L, 1);
    assertFsGateAllowed("sys.loadchunk_env", pathCStr, false, false);
    luaL_checktype(L, 2, LUA_TTABLE);
    bool ok = false;
    {
        std::string path(pathCStr);
        ok = callChunkWithEnv(L, path, 2);
    }
    if (!ok) return lua_error(L);
    return 1;
}

// ---------------------------------------------------------------- plugins ---

std::mutex g_pluginMutex;
std::unordered_map<std::string, void*> g_pluginHandles;

int api_gettop(lua_State* L) { return lua_gettop(L); }
void api_settop(lua_State* L, int idx) { lua_settop(L, idx); }
int api_type(lua_State* L, int idx) { return lua_type(L, idx); }
void api_pushnil(lua_State* L) { lua_pushnil(L); }
void api_pushboolean(lua_State* L, int b) { lua_pushboolean(L, b); }
void api_pushinteger(lua_State* L, int64_t n) { lua_pushinteger(L, static_cast<lua_Integer>(n)); }
void api_pushnumber(lua_State* L, double n) { lua_pushnumber(L, static_cast<lua_Number>(n)); }
void api_pushlstring(lua_State* L, const char* s, size_t len) { lua_pushlstring(L, s, len); }
void api_pushstring(lua_State* L, const char* s) { lua_pushstring(L, s); }
void api_pushcclosure(lua_State* L, lua_CFunction fn, int n) { lua_pushcclosure(L, fn, n); }
void api_createtable(lua_State* L, int narr, int nrec) { lua_createtable(L, narr, nrec); }
void api_setfield(lua_State* L, int idx, const char* k) { lua_setfield(L, idx, k); }
void api_getfield(lua_State* L, int idx, const char* k) { lua_getfield(L, idx, k); }
void api_rawseti(lua_State* L, int idx, int64_t n) { lua_rawseti(L, idx, static_cast<lua_Integer>(n)); }
void api_rawgeti(lua_State* L, int idx, int64_t n) { lua_rawgeti(L, idx, static_cast<lua_Integer>(n)); }
int api_toboolean(lua_State* L, int idx) { return lua_toboolean(L, idx); }
int64_t api_tointeger(lua_State* L, int idx) { return static_cast<int64_t>(lua_tointeger(L, idx)); }
double api_tonumber(lua_State* L, int idx) { return static_cast<double>(lua_tonumber(L, idx)); }
const char* api_tolstring(lua_State* L, int idx, size_t* len) { return lua_tolstring(L, idx, len); }
const char* api_checklstring(lua_State* L, int arg, size_t* len) { return luaL_checklstring(L, arg, len); }
int64_t api_checkinteger(lua_State* L, int arg) { return static_cast<int64_t>(luaL_checkinteger(L, arg)); }
double api_checknumber(lua_State* L, int arg) { return static_cast<double>(luaL_checknumber(L, arg)); }
int api_raise_error(lua_State* L, const char* msg) { return luaL_error(L, "%s", msg ? msg : "plugin error"); }

// v1.1 appended callbacks
int api_is_interrupted(void) { return isInterrupted() ? 1 : 0; }
void api_log(const char* level, const char* msg) {
    FILE* out = (level && std::strcmp(level, "error") == 0) ? stderr : stdout;
    std::lock_guard<std::mutex> lock(g_logMutex);
    std::fprintf(out, "[gcpkg:%s] %s\n", level ? level : "info", msg ? msg : "");
    std::fflush(out);
}
int api_pcall(lua_State* L, int nargs, int nresults) { return lua_pcall(L, nargs, nresults, 0); }
int api_next(lua_State* L, int idx) { return lua_next(L, idx); }
size_t api_rawlen(lua_State* L, int idx) { return static_cast<size_t>(lua_rawlen(L, idx)); }
void* api_newuserdata(lua_State* L, size_t sz) { return lua_newuserdatauv(L, sz, 0); }
void* api_touserdata(lua_State* L, int idx) { return lua_touserdata(L, idx); }
void api_pushlightuserdata(lua_State* L, void* p) { lua_pushlightuserdata(L, p); }
int api_newmetatable(lua_State* L, const char* tname) { return luaL_newmetatable(L, tname); }
void api_setmetatable(lua_State* L, int idx) { lua_setmetatable(L, idx); }
int api_upvalueindex(int i) { return lua_upvalueindex(i); }

const gcpkg_plugin_api_t g_pluginApi = {
    GCPKG_PLUGIN_ABI_MAJOR,
    static_cast<uint32_t>(sizeof(gcpkg_plugin_api_t)),
    static_cast<int32_t>(LUA_VERSION_NUM),
    GCPKG_PLUGIN_ABI_MINOR,
    api_gettop, api_settop, api_type,
    api_pushnil, api_pushboolean, api_pushinteger, api_pushnumber,
    api_pushlstring, api_pushstring, api_pushcclosure,
    api_createtable, api_setfield, api_getfield, api_rawseti, api_rawgeti,
    api_toboolean, api_tointeger, api_tonumber, api_tolstring,
    api_checklstring, api_checkinteger, api_checknumber,
    api_raise_error,
    api_is_interrupted, api_log, api_pcall, api_next, api_rawlen,
    api_newuserdata, api_touserdata, api_pushlightuserdata,
    api_newmetatable, api_setmetatable, api_upvalueindex,
    /* v1.2 */
    nullptr,
};

void* rpc_alloc(size_t bytes) { return std::malloc(bytes); }
void rpc_free(void* ptr) { std::free(ptr); }

const gcpkg_rpc_host_t g_rpcHost = {
    1u,
    static_cast<uint32_t>(sizeof(gcpkg_rpc_host_t)),
    api_is_interrupted,
    api_log,
    rpc_alloc,
    rpc_free,
    /* v1.2 */
    nullptr,
};

int l_rpc_dispatch(lua_State* L) {
    auto fn = reinterpret_cast<gcpkg_rpc_invoke_fn>(lua_touserdata(L, lua_upvalueindex(1)));
    if (!fn) return luaL_error(L, "gcpkg_rpc_v1: null invoke function pointer");
    const char* method = luaL_checkstring(L, 1);
    std::size_t metaLen = 0, payloadLen = 0;
    const char* metaStr = luaL_optlstring(L, 2, "{}", &metaLen);
    const char* payloadStr = luaL_optlstring(L, 3, "", &payloadLen);
    gcpkg_rpc_response_t resp{};
    struct RpcRespGuard {
        gcpkg_rpc_response_t* r;
        ~RpcRespGuard() {
            if (r->meta_json) { std::free(r->meta_json); r->meta_json = nullptr; }
            if (r->payload) { std::free(r->payload); r->payload = nullptr; }
        }
    } guard{&resp};
    int rc = fn(&g_rpcHost, method, {metaStr, metaLen}, {payloadStr, payloadLen}, &resp);
    lua_pushinteger(L, rc != 0 ? rc : resp.status);
    if (resp.meta_json && resp.meta_len > 0) {
        lua_pushlstring(L, resp.meta_json, resp.meta_len);
    } else {
        lua_pushliteral(L, "{}");
    }
    if (resp.payload && resp.payload_len > 0) {
        lua_pushlstring(L, resp.payload, resp.payload_len);
    } else {
        lua_pushliteral(L, "");
    }
    return 3;
}

int l_rpc_shutdown(lua_State* L) {
    using ShutdownFn = void (*)(void);
    auto fn = reinterpret_cast<ShutdownFn>(lua_touserdata(L, lua_upvalueindex(1)));
    if (fn) fn();
    return 0;
}

int l_rpc_health(lua_State* L) {
    using HealthFn = int (*)(void);
    auto fn = reinterpret_cast<HealthFn>(lua_touserdata(L, lua_upvalueindex(1)));
    lua_pushinteger(L, fn ? fn() : 0);
    return 1;
}

int l_plugin_abi(lua_State* L) {
    RuntimeConfig* c = configOf(L);
    lua_newtable(L);
    lua_pushinteger(L, GCPKG_PLUGIN_ABI_MAJOR);
    lua_setfield(L, -2, "abi_version");
    lua_pushinteger(L, GCPKG_PLUGIN_ABI_MAJOR);
    lua_setfield(L, -2, "abi_major");
    lua_pushinteger(L, GCPKG_PLUGIN_ABI_MINOR);
    lua_setfield(L, -2, "abi_minor");
    lua_pushinteger(L, static_cast<lua_Integer>(sizeof(gcpkg_plugin_api_t)));
    lua_setfield(L, -2, "struct_size");
    lua_pushinteger(L, 1);
    lua_setfield(L, -2, "rpc_version");
    lua_pushinteger(L, static_cast<lua_Integer>(sizeof(gcpkg_rpc_host_t)));
    lua_setfield(L, -2, "rpc_struct_size");
    lua_pushinteger(L, LUA_VERSION_NUM);
    lua_setfield(L, -2, "lua_version_num");
    lua_pushliteral(L, LUA_RELEASE);
    lua_setfield(L, -2, "lua_release");
#if defined(_WIN32)
    lua_pushliteral(L, ".dll");
#elif defined(__APPLE__)
    lua_pushliteral(L, ".dylib");
#else
    lua_pushliteral(L, ".so");
#endif
    lua_setfield(L, -2, "ext");
    // Prefer relocatable share-relative header path before build-host fallback!
    std::string pluginIncDir;
    if (c && !c->share.empty()) {
        std::error_code ec;
        fs::path sharePath = fsPathFromUtf8(c->share);
        fs::path installedInc = sharePath / "include";
        fs::path sourceInc = sharePath / "Source" / "Core";
        if (fs::is_regular_file(installedInc / "PluginABI.h", ec) && !ec) {
            auto u8 = installedInc.generic_u8string();
            pluginIncDir.assign(reinterpret_cast<const char*>(u8.data()), u8.size());
        } else if (fs::is_regular_file(sourceInc / "PluginABI.h", ec) && !ec) {
            auto u8 = sourceInc.generic_u8string();
            pluginIncDir.assign(reinterpret_cast<const char*>(u8.data()), u8.size());
        }
    }
#ifdef GCPKG_PLUGIN_INCLUDE_DIR
    if (pluginIncDir.empty()) pluginIncDir = GCPKG_PLUGIN_INCLUDE_DIR;
#endif
    if (!pluginIncDir.empty()) {
        lua_pushlstring(L, pluginIncDir.data(), pluginIncDir.size());
        lua_setfield(L, -2, "plugin_include_dir");
    }
    lua_newtable(L);
#ifdef GCPKG_LUA_INCLUDE_DIRS
    {
        std::string raw(GCPKG_LUA_INCLUDE_DIRS);
        std::size_t start = 0;
        lua_Integer idx = 1;
        while (start <= raw.size()) {
            std::size_t pos = raw.find(';', start);
            std::string part = raw.substr(start, pos == std::string::npos ? std::string::npos : pos - start);
            if (!part.empty()) {
                lua_pushlstring(L, part.data(), part.size());
                lua_rawseti(L, -2, idx++);
            }
            if (pos == std::string::npos) break;
            start = pos + 1;
        }
    }
#endif
    lua_setfield(L, -2, "lua_include_dirs");
    return 1;
}

int l_load_plugin(lua_State* L) {
    const char* rawPath = luaL_checkstring(L, 1);
    if (isFormalNoExecMode()) {
        std::fprintf(stderr,
            "FATAL [E_FORMAL_NATIVE_PLUGIN_FORBIDDEN]: C++20 microkernel aborted native plugin dlopen('%s') "
            "during formal verification!\n", rawPath ? rawPath : "<null>");
        std::fflush(stderr);
        std::abort();
    }
    assertFsGateAllowed("sys.load_plugin", rawPath, false, false);
    const char* reqSym = luaL_checkstring(L, 2);
    const char* abiMode = luaL_optstring(L, 3, "gcpkg_vtable");
    if (!reqSym || !*reqSym) {
        return luaL_error(L, "gcpkg.sys.load_plugin: explicit entrypoint symbol name is required");
    }
    bool useVtable = (std::strcmp(abiMode, "gcpkg_vtable") == 0);
    bool useLuaCapi = (std::strcmp(abiMode, "lua_capi") == 0);
    bool useRpcV1 = (std::strcmp(abiMode, "gcpkg_rpc_v1") == 0);
    if (!useVtable && !useLuaCapi && !useRpcV1) {
        return luaL_error(L, "gcpkg.sys.load_plugin: unsupported abi_mode '%s'", abiMode);
    }
    void* rawFn = nullptr;
    void* shutdownFn = nullptr;
    void* healthFn = nullptr;
    std::string errMsg;
    {
        std::error_code ec;
        fs::path p = fsPathFromUtf8(rawPath);
        fs::path can = fs::weakly_canonical(p, ec);
        fs::path eff = ec ? p : can;
        auto u8 = eff.u8string();
        std::string pathStr(reinterpret_cast<const char*>(u8.data()), u8.size());
        if (!fs::is_regular_file(eff, ec) || ec) {
            errMsg = "native plugin not found: " + pathStr;
        } else {
            void* handle = nullptr;
            {
                std::lock_guard<std::mutex> lock(g_pluginMutex);
                auto it = g_pluginHandles.find(pathStr);
                if (it != g_pluginHandles.end()) {
                    handle = it->second;
                } else {
#if defined(_WIN32)
                    std::wstring wp = utf8ToWide(pathStr.c_str());
                    handle = static_cast<void*>(wp.empty() ? LoadLibraryA(pathStr.c_str()) : LoadLibraryW(wp.c_str()));
                    if (!handle) errMsg = "LoadLibrary failed for native plugin: " + pathStr;
#else
                    handle = dlopen(pathStr.c_str(), RTLD_NOW | RTLD_LOCAL);
                    if (!handle) {
                        const char* de = dlerror();
                        errMsg = std::string("dlopen failed for native plugin '") + pathStr + "': " + (de ? de : "unknown");
                    }
#endif
                    if (handle) g_pluginHandles[pathStr] = handle;
                }
            }
            if (handle) {
                auto lookupSym = [&](const std::string& sym) -> void* {
#if defined(_WIN32)
                    return reinterpret_cast<void*>(GetProcAddress(static_cast<HMODULE>(handle), sym.c_str()));
#else
                    return dlsym(handle, sym.c_str());
#endif
                };
                rawFn = lookupSym(reqSym);
                if (!rawFn) {
                    errMsg = std::string("native plugin '") + pathStr + "' does not export symbol '" + reqSym + "'";
                } else if (useRpcV1 || useVtable) {
                    shutdownFn = lookupSym(std::string(reqSym) + "_shutdown");
                    healthFn = lookupSym(std::string(reqSym) + "_health");
                }
            }
        }
    }
    if (!rawFn) return luaL_error(L, "%s", errMsg.c_str());
    if (useVtable) {
        auto vfn = reinterpret_cast<gcpkg_plugin_vtable_entry_t>(rawFn);
        int nret = vfn(&g_pluginApi, L);
        if (nret > 0 && lua_istable(L, -1)) {
            if (shutdownFn) {
                lua_getfield(L, -1, "shutdown");
                bool hasShutdown = !lua_isnil(L, -1);
                lua_pop(L, 1);
                if (!hasShutdown) {
                    lua_pushlightuserdata(L, shutdownFn);
                    lua_pushcclosure(L, l_rpc_shutdown, 1);
                    lua_setfield(L, -2, "shutdown");
                }
            }
            if (healthFn) {
                lua_getfield(L, -1, "health");
                bool hasHealth = !lua_isnil(L, -1);
                lua_pop(L, 1);
                if (!hasHealth) {
                    lua_pushlightuserdata(L, healthFn);
                    lua_pushcclosure(L, l_rpc_health, 1);
                    lua_setfield(L, -2, "health");
                }
            }
        }
        return nret > 0 ? nret : 0;
    }
    if (useRpcV1) {
        lua_createtable(L, 0, 3);
        lua_pushlightuserdata(L, rawFn);
        lua_pushcclosure(L, l_rpc_dispatch, 1);
        lua_setfield(L, -2, "invoke");
        if (shutdownFn) {
            lua_pushlightuserdata(L, shutdownFn);
            lua_pushcclosure(L, l_rpc_shutdown, 1);
            lua_setfield(L, -2, "shutdown");
        }
        if (healthFn) {
            lua_pushlightuserdata(L, healthFn);
            lua_pushcclosure(L, l_rpc_health, 1);
            lua_setfield(L, -2, "health");
        }
        return 1;
    }
    lua_pushcfunction(L, reinterpret_cast<lua_CFunction>(rawFn));
    lua_call(L, 0, 1);
    return 1;
}

void createEnv(lua_State* L, RuntimeConfig* c, bool isWorker) {
    lua_newtable(L);
    int e = lua_absindex(L, -1);

    const char* allowed[] = {"assert",  "error",         "ipairs", "pairs",
                             "next",    "select",        "tonumber", "tostring",
                             "type",    "pcall",         "xpcall", "setmetatable",
                             "getmetatable", "rawget",   "rawset", "rawequal",
                             "rawlen",  "table",         "string", "math",
                             "utf8",    "print",         "warn"};
    for (const char* name : allowed) {
        lua_getglobal(L, name);
        lua_setfield(L, e, name);
    }

    // Harden `string` library: remove `string.dump` (prevents bytecode extraction) and
    // lock the global string metatable so no script can mutate `getmetatable("").__index`.
    lua_getfield(L, e, "string");
    if (lua_istable(L, -1)) {
        lua_pushnil(L);
        lua_setfield(L, -2, "dump");
    }
    lua_pop(L, 1);
    lua_pushliteral(L, "");
    if (lua_getmetatable(L, -1)) {
        lua_pushliteral(L, "gcpkg.string");
        lua_setfield(L, -2, "__metatable");
        lua_pop(L, 1);
    }
    lua_pop(L, 1);

    lua_newtable(L);
    lua_getglobal(L, "os");
    const char* osfns[] = {"time", "date", "clock", "difftime", "getenv"};
    for (const char* name : osfns) {
        lua_getfield(L, -1, name);
        lua_setfield(L, -3, name);
    }
    lua_pop(L, 1);
    lua_setfield(L, e, "os");

    lua_newtable(L);
    pushLoaded(L);
    lua_setfield(L, -2, "loaded");
    lua_setfield(L, e, "package");

    lua_pushvalue(L, e);
    reg(L, c, "require", l_require);
    lua_pop(L, 1);

    if (isWorker) {
        lua_pushboolean(L, 1);
        lua_setfield(L, e, "GCPKG_WORKER_VM");
    }

    lua_newtable(L);
    int g = lua_absindex(L, -1);

    // Microkernel-private `gcpkg.sys` (7 irreducible primitive groups; sealed away
    // from all port/plugin scripts via `loadchunk_env` in `lua/gcpkg/sandbox.lua`).
    lua_newtable(L);
    // 1. Process & byte-stream pipe channels + locks + signals
    reg(L, c, "exec", l_exec);
    reg(L, c, "capture", l_capture);
    reg(L, c, "spawn_bg", l_spawn_bg);
    reg(L, c, "spawn_channel", l_spawn_channel);
    reg(L, c, "channel_read", l_channel_read);
    reg(L, c, "channel_write", l_channel_write);
    reg(L, c, "channel_close", l_channel_close);
    reg(L, c, "poll_channels", l_poll_channels);
    reg(L, c, "ctrl_has", l_ctrl_has);
    reg(L, c, "ctrl_read", l_ctrl_read);
    reg(L, c, "ctrl_write", l_ctrl_write);
    reg(L, c, "ctrl_poll", l_ctrl_poll);
    reg(L, c, "stdin_isatty", l_stdin_isatty);
    reg(L, c, "stdin_read", l_stdin_read);
    reg(L, c, "stdout_write", l_stdout_write);
    reg(L, c, "stderr_write", l_stderr_write);
    reg(L, c, "poll_pid", l_poll_pid);
    reg(L, c, "pid_alive", l_pid_alive);
    reg(L, c, "pid_start_time", l_pid_start_time);
    reg(L, c, "stop_pid", l_stop_pid);
    reg(L, c, "sleep_ms", l_sleep_ms);
    reg(L, c, "interrupted", l_interrupted);
    reg(L, c, "lock_formal_mode", l_lock_formal_mode);
    reg(L, c, "is_formal_mode", l_is_formal_mode);
    reg(L, c, "formal_kernel_guard", l_formal_kernel_guard);
    reg(L, c, "register_allowed_exec", l_register_allowed_exec);
    reg(L, c, "clear_allowed_exec", l_clear_allowed_exec);
    reg(L, c, "set_exec_allowlist_enforced", l_set_exec_allowlist_enforced);
    reg(L, c, "is_exec_allowlist_enforced", l_is_exec_allowlist_enforced);
    reg(L, c, "list_allowed_exec", l_list_allowed_exec);
    reg(L, c, "list_observed_exec", l_list_observed_exec);
    reg(L, c, "fs_gate_configure", l_fs_gate_configure);
    reg(L, c, "fs_gate_allow_read", l_fs_gate_allow_read);
    reg(L, c, "fs_gate_allow_write", l_fs_gate_allow_write);
    reg(L, c, "fs_gate_revoke_write", l_fs_gate_revoke_write);
    reg(L, c, "fs_gate_add_forbidden_dir", l_fs_gate_add_forbidden_dir);
    reg(L, c, "fs_gate_set_enforced", l_fs_gate_set_enforced);
    reg(L, c, "fs_gate_is_enforced", l_fs_gate_is_enforced);
    reg(L, c, "fatal_abort", l_fatal_abort);
    reg(L, c, "lock_file", l_lock_file);
    reg(L, c, "unlock_file", l_unlock_file);
    // 2. Filesystem & time
    reg(L, c, "now", l_now);
    reg(L, c, "now_ms", l_now_ms);
    reg(L, c, "size", l_size);
    reg(L, c, "mtime", l_mtime);
    reg(L, c, "read", l_read);
    reg(L, c, "read_files", l_read_files);
    reg(L, c, "read_head", l_read_head);
    reg(L, c, "hash_dir_trees", l_hash_dir_trees);
    reg(L, c, "write", l_write);
    reg(L, c, "append", l_append);
    reg(L, c, "mkdir", l_mkdir);
    reg(L, c, "rm", l_rm);
    reg(L, c, "copy", l_copy);
    reg(L, c, "copy_files", l_copy_files);
    reg(L, c, "scan_files_for_substrings", l_scan_files_for_substrings);
    reg(L, c, "rename", l_rename);
    reg(L, c, "fsync_file", l_fsync_file);
    reg(L, c, "fsync_dir", l_fsync_dir);
    reg(L, c, "readlink", l_readlink);
    reg(L, c, "stat", l_stat);
    reg(L, c, "lstat", l_lstat);
    reg(L, c, "is_executable", l_is_executable);
    reg(L, c, "chmod", l_chmod);
    reg(L, c, "isdir", l_isdir);
    reg(L, c, "isfile", l_isfile);
    reg(L, c, "exists", l_exists);
    reg(L, c, "is_symlink", l_is_symlink);
    reg(L, c, "listdir", l_listdir);
    reg(L, c, "walk_files", l_walk_files);
    reg(L, c, "walk_tree", l_walk_tree);
    reg(L, c, "cwd", l_cwd);
    reg(L, c, "realpath", l_realpath);
    reg(L, c, "symlink", l_symlink);
    reg(L, c, "getenv", l_getenv);
    // 3. Pure data codecs & zero-dep internal SHA-256 + canonical_encode_v1 (§9.4)
    reg(L, c, "yaml_parse", l_yaml_parse);
    reg(L, c, "yaml_parse_file", l_yaml_parse_file);
    reg(L, c, "json_encode", l_json_encode);
    reg(L, c, "json_decode", l_json_decode);
    reg(L, c, "empty_array", l_json_empty_array);
    pushJsonNull(L);
    lua_setfield(L, -2, "json_null");
    reg(L, c, "canonical_encode_v1", l_canonical_encode_v1);
    reg(L, c, "canonical_hash_v1", l_canonical_hash_v1);
    reg(L, c, "sha256_str", l_sha256_str);
    reg(L, c, "sha256_file", l_sha256_file);
    reg(L, c, "sha256_files", l_sha256_files);
    // 4. Raw host bootstrap facts
    reg(L, c, "arch", l_arch);
    reg(L, c, "os", l_os);
    reg(L, c, "uname", l_uname);
    reg(L, c, "host_id", l_host_id);
    reg(L, c, "path_sep", l_path_sep);
    reg(L, c, "nproc", l_nproc);
    reg(L, c, "pid", l_pid);
    reg(L, c, "log", l_log);
    reg(L, c, "set_verbose", l_set_verbose);
    reg(L, c, "cpu_usage", l_cpu_usage);
    reg(L, c, "trace_configure", l_trace_configure);
    reg(L, c, "trace_is_enabled", l_trace_is_enabled);
    reg(L, c, "trace_start", l_trace_start);
    reg(L, c, "trace_phase", l_trace_phase);
    reg(L, c, "trace_detail", l_trace_detail);
    reg(L, c, "trace_end", l_trace_end);
    reg(L, c, "trace_progress", l_trace_progress);
    reg(L, c, "trace_inc_done", l_trace_inc_done);
    reg(L, c, "roots", l_roots);
    reg(L, c, "add_root", l_add_root);
    reg(L, c, "share", l_share);
    reg(L, c, "lua_root", l_lua_root);
    reg(L, c, "exe", l_exe);
    // 5. Sealed chunk & native module loaders
    reg(L, c, "loadchunk", l_loadchunk);
    reg(L, c, "loadchunk_env", l_loadchunk_env);
    reg(L, c, "load_plugin", l_load_plugin);
    reg(L, c, "plugin_abi", l_plugin_abi);
    // 6. Generic multi-VM concurrency & fast tree scan
    reg(L, c, "parallel_exec", l_parallel_exec);
    reg(L, c, "parallel_map", l_parallel_map);
    reg(L, c, "parallel_dag", l_parallel_dag);
    reg(L, c, "scan_ports", l_scan_ports);
    lua_setfield(L, g, "sys");

    lua_createtable(L, static_cast<int>(c->args.size()), 0);
    for (std::size_t i = 0; i < c->args.size(); ++i) {
        lua_pushlstring(L, c->args[i].data(), c->args[i].size());
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    lua_setfield(L, g, "args");

    lua_pushlstring(L, c->exe.data(), c->exe.size());
    lua_setfield(L, g, "exe");
    lua_pushlstring(L, c->share.data(), c->share.size());
    lua_setfield(L, g, "share");
    lua_pushliteral(L, "0.3.0");
    lua_setfield(L, g, "version");

    lua_setfield(L, e, "gcpkg");

    lua_pushvalue(L, e);
    lua_setfield(L, e, "_G");

    lua_pushlightuserdata(L, &kEnvKey);
    lua_pushvalue(L, e);
    lua_rawset(L, LUA_REGISTRYINDEX);
}

std::string resolveSelfExe(int argc, char** argv) {
    std::string exe = (argc > 0 && argv[0]) ? argv[0] : "gcpkg";
#if defined(_WIN32)
    wchar_t wbuf[4096];
    DWORD n = GetModuleFileNameW(nullptr, wbuf, 4096);
    if (n > 0 && n < 4096) {
        int u8 = WideCharToMultiByte(CP_UTF8, 0, wbuf, static_cast<int>(n), nullptr, 0, nullptr, nullptr);
        if (u8 > 0) {
            std::string s(static_cast<std::size_t>(u8), '\0');
            WideCharToMultiByte(CP_UTF8, 0, wbuf, static_cast<int>(n), s.data(), u8, nullptr, nullptr);
            exe = s;
        }
    }
#elif defined(__APPLE__)
    uint32_t sz = 0;
    _NSGetExecutablePath(nullptr, &sz);
    if (sz > 0) {
        std::string buf(sz, '\0');
        if (_NSGetExecutablePath(buf.data(), &sz) == 0) {
            exe = buf.c_str();
        }
    }
#elif defined(__FreeBSD__)
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PATHNAME, -1};
    char buf[4096];
    size_t sz = sizeof(buf);
    if (::sysctl(mib, 4, buf, &sz, nullptr, 0) == 0 && sz > 0) {
        exe = buf;
    }
#elif defined(__linux__) || defined(__ANDROID__)
    char buf[4096];
    ssize_t n = ::readlink("/proc/self/exe", buf, sizeof(buf) - 1);
    if (n > 0) {
        buf[n] = '\0';
        exe = buf;
    }
#endif
    std::error_code ec;
    fs::path canExe = fs::weakly_canonical(fsPathFromUtf8(exe), ec);
    if (ec) return exe;
    auto u8 = canExe.generic_u8string();
    return std::string(reinterpret_cast<const char*>(u8.data()), u8.size());
}

std::string findShare(const std::string& exe) {
    std::vector<std::string> candidates;
    if (const char* env = std::getenv("GCPKG_SHARE")) {
        candidates.emplace_back(env);
    }
    fs::path exeDir = fsPathFromUtf8(exe).parent_path();
    {
        auto u8a = (exeDir / ".." / "share" / "gcpkg").lexically_normal().generic_u8string();
        candidates.emplace_back(reinterpret_cast<const char*>(u8a.data()), u8a.size());
        auto u8b = (exeDir / ".." / "..").lexically_normal().generic_u8string();
        candidates.emplace_back(reinterpret_cast<const char*>(u8b.data()), u8b.size());
    }
    candidates.push_back(GCPKG_SOURCE_ROOT);
    std::error_code ec;
    {
        auto u8c = fs::current_path(ec).generic_u8string();
        candidates.emplace_back(reinterpret_cast<const char*>(u8c.data()), u8c.size());
    }
    for (const auto& p : candidates) {
        ec.clear();
        fs::path fp = fsPathFromUtf8(p);
        if (fs::is_regular_file(fp / "lua" / "main.lua", ec) && !ec) {
            fs::path can = fs::weakly_canonical(fp, ec);
            if (ec) return p;
            auto u8 = can.generic_u8string();
            return std::string(reinterpret_cast<const char*>(u8.data()), u8.size());
        }
    }
    return candidates.back();
}

std::vector<std::string> initialRoots(const std::string& share) {
    std::vector<std::string> roots;
    if (const char* env = std::getenv("GCPKG_LUA_PATH")) {
        std::string s(env);
#if defined(_WIN32)
        const char sep = ';';
#else
        const char sep = ':';
#endif
        std::size_t start = 0;
        while (start <= s.size()) {
            std::size_t pos = s.find(sep, start);
            std::string part = s.substr(start, pos == std::string::npos ? std::string::npos : pos - start);
            if (!part.empty()) roots.push_back(part);
            if (pos == std::string::npos) break;
            start = pos + 1;
        }
    }
    roots.push_back(share + "/lua");
    return roots;
}

void printLuaError(lua_State* L) {
    const char* msg = lua_tostring(L, -1);
    std::lock_guard<std::mutex> lock(g_logMutex);
    std::fprintf(stderr, "[gcpkg:error] %s\n", msg ? msg : "(unknown Lua error)");
}

bool envTruthy(const char* name) {
    const char* v = std::getenv(name);
    if (!v || !*v) return false;
    return std::strcmp(v, "0") != 0 && std::strcmp(v, "false") != 0;
}

}  // namespace

lua_State* createSandboxedState(RuntimeConfig* cfg, bool isWorker) {
    lua_State* L = luaL_newstate();
    if (!L) return nullptr;
    luaL_openlibs(L);
    createEnv(L, cfg, isWorker);
    lua_pop(L, 1);
    return L;
}

bool callSandboxedModuleFn(lua_State* L, const std::string& moduleName,
                           const std::string& fnName, int nargs) {
    int firstArg = lua_gettop(L) - nargs + 1;
    pushEnv(L);
    lua_getfield(L, -1, "require");
    lua_remove(L, -2);
    lua_pushlstring(L, moduleName.data(), moduleName.size());
    if (lua_pcall(L, 1, 1, 0) != LUA_OK) {
        lua_insert(L, firstArg);
        lua_settop(L, firstArg);
        return false;
    }
    if (!lua_istable(L, -1)) {
        lua_pop(L, 1);
        lua_pushfstring(L, "module '%s' did not return a table", moduleName.c_str());
        lua_insert(L, firstArg);
        lua_settop(L, firstArg);
        return false;
    }
    lua_getfield(L, -1, fnName.c_str());
    lua_remove(L, -2);
    if (!lua_isfunction(L, -1)) {
        lua_pop(L, 1);
        lua_pushfstring(L, "module '%s' has no function '%s'", moduleName.c_str(), fnName.c_str());
        lua_insert(L, firstArg);
        lua_settop(L, firstArg);
        return false;
    }
    lua_insert(L, firstArg);
    return lua_pcall(L, nargs, 1, 0) == LUA_OK;
}

}  // namespace gcpkg

int gcpkg_main(int argc, char** argv) {
#if defined(SIGPIPE)
    std::signal(SIGPIPE, SIG_IGN);
#endif
#if defined(_WIN32)
    SetConsoleCtrlHandler(gcpkg::winCtrlHandler, TRUE);
    std::signal(SIGINT, gcpkg::handleSignal);
    std::signal(SIGTERM, gcpkg::handleSignal);
#else
    struct sigaction sa {};
    sa.sa_handler = gcpkg::handleSignal;
    sigemptyset(&sa.sa_mask);
    sa.sa_flags = 0;  // Deliberately omit SA_RESTART so blocking waitpid/poll wake immediately on Ctrl+C
    ::sigaction(SIGINT, &sa, nullptr);
    ::sigaction(SIGTERM, &sa, nullptr);
#endif

    std::string exe = gcpkg::resolveSelfExe(argc, argv);
    {
        std::string regErr;
        gcpkg::registerAllowedExecutable(exe, "self", "gcpkg-self", regErr);
        // Full-path executable allowlist is permanently enforced (un-disableable).
        gcpkg::setExecAllowlistEnforced(true);
    }

    gcpkg::RuntimeConfig c;
    c.exe = exe;
    {
        auto u8 = gcpkg::fsPathFromUtf8(exe).parent_path().generic_u8string();
        c.exeDir.assign(reinterpret_cast<const char*>(u8.data()), u8.size());
    }
    c.share = gcpkg::findShare(exe);
    c.roots = gcpkg::initialRoots(c.share);
    c.verbose.store(gcpkg::envTruthy("GCPKG_VERBOSE"), std::memory_order_relaxed);
    if (gcpkg::envTruthy("GCPKG_FORMAL_MODE")) {
        gcpkg::lockFormalNoExecMode();
    }
    bool seenDoubleDash = false;
    for (int i = 1; i < argc; ++i) {
        c.args.emplace_back(argv[i]);
        if (std::strcmp(argv[i], "--") == 0) {
            seenDoubleDash = true;
        } else if (!seenDoubleDash && std::strcmp(argv[i], "--formal-test") == 0) {
            gcpkg::lockFormalNoExecMode();
        }
    }

    lua_State* L = gcpkg::createSandboxedState(&c, /*isWorker=*/false);
    if (!L) {
        std::fprintf(stderr, "gcpkg: cannot create Lua state\n");
        return 2;
    }

    std::string mainPath = c.share + "/lua/main.lua";
    std::error_code ec;
    if (!fs::is_regular_file(gcpkg::fsPathFromUtf8(mainPath), ec) || ec) {
        std::fprintf(stderr, "gcpkg: Lua engine not found at %s (set GCPKG_SHARE)\n", mainPath.c_str());
        lua_close(L);
        return 2;
    }
    if (!gcpkg::callChunk(L, mainPath)) {
        gcpkg::printLuaError(L);
        lua_close(L);
        return 2;
    }
    lua_getfield(L, -1, "run");
    if (!lua_isfunction(L, -1)) {
        std::fprintf(stderr, "gcpkg: lua/main.lua must return a table with run(args)\n");
        lua_close(L);
        return 2;
    }
    lua_createtable(L, static_cast<int>(c.args.size()), 0);
    for (std::size_t i = 0; i < c.args.size(); ++i) {
        lua_pushlstring(L, c.args[i].data(), c.args[i].size());
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    if (lua_pcall(L, 1, 1, 0) != LUA_OK) {
        gcpkg::stopTraceMonitor();
        gcpkg::printLuaError(L);
        lua_close(L);
        return 1;
    }
    int code = 0;
    if (lua_isinteger(L, -1)) code = static_cast<int>(lua_tointeger(L, -1));
    else if (lua_isboolean(L, -1)) code = lua_toboolean(L, -1) ? 0 : 1;
    gcpkg::stopTraceMonitor();
    lua_close(L);
    return code;
}
