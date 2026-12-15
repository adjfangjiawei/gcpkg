#include "Process.h"

#include <algorithm>
#include <atomic>
#include <cctype>
#include <cerrno>
#include <chrono>
#include <condition_variable>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <memory>
#include <mutex>
#include <shared_mutex>
#include <thread>
#include <unordered_map>

#if defined(_WIN32)
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <fcntl.h>
#include <poll.h>
#include <sys/file.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#if defined(__linux__)
#include <cstddef>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/seccomp.h>
#include <sched.h>
#include <sys/prctl.h>
#include <sys/syscall.h>
#endif
extern char** environ;
#endif

namespace fs = std::filesystem;

namespace gcpkg {

namespace {

std::mutex g_envMutex;
std::mutex g_chanMutex;
std::mutex g_lockMutex;
std::atomic<int64_t> g_nextHandleId{1};
std::atomic<int64_t> g_nextLockId{1};
std::atomic<bool> g_interruptedFlag{false};
std::atomic<bool> g_formalNoExecMode{false};
std::mutex g_formalGuardMutex;
std::string g_formalKernelGuard = "inactive";
#if defined(_WIN32)
HANDLE g_formalJobHandle = nullptr;
#endif

// Full-path Registered Executable Allowlist state (ALWAYS ON BY DEFAULT, UN-DISABLEABLE!)
std::mutex g_allowlistMutex;
std::atomic<bool> g_execAllowlistEnforced{true};
std::string g_selfExeRegistered;
std::unordered_map<std::string, RegisteredExecutable> g_allowedByExact;
std::unordered_map<std::string, RegisteredExecutable> g_allowedByCanon;
std::vector<std::string> g_observedExecutions;

// Store-External Filesystem Boundary Gate state
std::shared_mutex g_fsGateMutex;
std::atomic<bool> g_fsGateEnforced{false};
std::atomic<bool> g_fsGateConfigured{false};
std::string g_fsGateStoreRoot;
std::vector<std::string> g_fsGateReadRoots;
std::vector<std::string> g_fsGateWriteRoots;
std::vector<std::string> g_fsGateExactReadFiles;
std::unordered_map<std::string, std::string> g_fsGateDirCanonCache;
std::unordered_map<std::string, std::string> g_formalFullCanonCache;

bool pathWithinRootKey(const std::string& p, const std::string& root);

void invalidateFsGateDirCacheUnlocked() {
    g_fsGateDirCanonCache.clear();
}

void invalidateFsGateDirCacheForUnlocked(const std::string& lexPath) {
    if (lexPath.empty() || g_fsGateDirCanonCache.empty()) return;
    for (auto it = g_fsGateDirCanonCache.begin(); it != g_fsGateDirCanonCache.end(); ) {
        if (pathWithinRootKey(it->first, lexPath) || pathWithinRootKey(it->second, lexPath)) {
            it = g_fsGateDirCanonCache.erase(it);
        } else {
            ++it;
        }
    }
}

std::string normalizeFsPathKey(const std::string& raw) {
    if (raw.empty()) return "";
    std::string s = raw;
    for (char& c : s) {
        if (c == '\\') c = '/';
    }
    std::string collapsed;
    collapsed.reserve(s.size());
    for (std::size_t i = 0; i < s.size(); ++i) {
        if (s[i] == '/' && !collapsed.empty() && collapsed.back() == '/') continue;
        collapsed.push_back(s[i]);
    }
    while (collapsed.size() > 1 && collapsed.back() == '/') {
        if (collapsed.size() == 3 && collapsed[1] == ':') break;
        collapsed.pop_back();
    }
#if defined(_WIN32)
    for (char& c : collapsed) {
        if (c >= 'A' && c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
    }
#endif
    return collapsed;
}

bool isAbsFast(const std::string& s) {
    if (s.empty()) return false;
    if (s[0] == '/' || s[0] == '\\') return true;
    return s.size() >= 3 && std::isalpha(static_cast<unsigned char>(s[0])) && s[1] == ':' && (s[2] == '/' || s[2] == '\\');
}

std::string lexicalNormFsPath(const std::string& raw) {
    if (raw.empty()) return "";
    // Zero-syscall fast path for already-normalized absolute paths without `.`/`..`/`\\`/`//`.
    if (raw[0] == '/' && raw.find('\\') == std::string::npos &&
        raw.find("//") == std::string::npos && raw.find("/.") == std::string::npos) {
        std::string s = raw;
        while (s.size() > 1 && s.back() == '/') s.pop_back();
        return s;
    }
    std::error_code ec;
    fs::path p(raw);
    if (!isAbsFast(raw)) {
        fs::path cwd = fs::current_path(ec);
        if (!ec) p = cwd / p;
    }
    auto u8 = p.lexically_normal().generic_u8string();
    return normalizeFsPathKey(std::string(reinterpret_cast<const char*>(u8.data()), u8.size()));
}

// Fast symlink-escape-proof canonicalization:
//   - Caches canonicalized parent directories in `g_fsGateDirCanonCache` (invalidated on rm/rename/symlink).
//   - For `checkParentOnly == true`: 0 syscalls on parent cache hit!
//   - For `checkParentOnly == false`: 1 `lstat` on parent cache hit; only calls `fs::weakly_canonical`
//     when the final path component itself is a symlink (so symlink escapes are 100% caught!).
std::string canonicalizeFsPathFast(const std::string& lexAbs, bool checkParentOnly) {
    if (lexAbs.empty()) return "";
    // In irreversible formal no-exec mode (Seccomp-BPF / JobObject), host FS & symlinks
    // are 100% immutable: cache verified canonical path per (lexAbs, checkParentOnly) so
    // repeated reads/stats pay ZERO 9p/NTFS `lstat` syscalls while still catching every
    // symlink escape on first touch!
    const bool formalRO = isFormalNoExecMode();
    if (formalRO) {
        std::string fkey = checkParentOnly ? ("P|" + lexAbs) : ("F|" + lexAbs);
        std::shared_lock<std::shared_mutex> lk(g_fsGateMutex);
        auto it = g_formalFullCanonCache.find(fkey);
        if (it != g_formalFullCanonCache.end()) {
            return it->second;
        }
    }
    auto storeFormal = [&](const std::string& res) -> const std::string& {
        if (formalRO) {
            std::string fkey = checkParentOnly ? ("P|" + lexAbs) : ("F|" + lexAbs);
            std::unique_lock<std::shared_mutex> lk(g_fsGateMutex);
            if (g_formalFullCanonCache.size() > 65536) g_formalFullCanonCache.clear();
            g_formalFullCanonCache[fkey] = res;
        }
        return res;
    };
    std::size_t slash = lexAbs.rfind('/');
    if (slash == std::string::npos || slash == 0) {
        if (checkParentOnly) return storeFormal(lexAbs);
#if !defined(_WIN32)
        struct stat st {};
        if (::lstat(lexAbs.c_str(), &st) != 0 || !S_ISLNK(st.st_mode)) {
            return storeFormal(lexAbs);
        }
#endif
        std::error_code ec;
        fs::path can = fs::weakly_canonical(fs::path(lexAbs), ec);
        if (!ec) {
            auto u8 = can.generic_u8string();
            return storeFormal(normalizeFsPathKey(std::string(reinterpret_cast<const char*>(u8.data()), u8.size())));
        }
        return storeFormal(lexAbs);
    }

    std::string parent = lexAbs.substr(0, slash);
    std::string base = lexAbs.substr(slash + 1);
    std::string canonParent;
    bool parentHit = false;
    {
        std::shared_lock<std::shared_mutex> lk(g_fsGateMutex);
        auto it = g_fsGateDirCanonCache.find(parent);
        if (it != g_fsGateDirCanonCache.end()) {
            canonParent = it->second;
            parentHit = true;
        }
    }
    if (!parentHit) {
        std::error_code ec;
        fs::path cp = fs::weakly_canonical(fs::path(parent), ec);
        if (!ec) {
            auto u8 = cp.generic_u8string();
            canonParent = normalizeFsPathKey(std::string(reinterpret_cast<const char*>(u8.data()), u8.size()));
        } else {
            canonParent = parent;
        }
        // Only cache existing directories so nonexistent parents don't bloat cache.
        std::error_code dec;
        if (fs::is_directory(fs::path(canonParent), dec) && !dec) {
            std::unique_lock<std::shared_mutex> lk(g_fsGateMutex);
            if (g_fsGateDirCanonCache.size() > 8192) g_fsGateDirCanonCache.clear();
            g_fsGateDirCanonCache[parent] = canonParent;
        }
    }

    std::string combined = (canonParent == "/") ? ("/" + base) : (canonParent + "/" + base);
    if (checkParentOnly) {
        return storeFormal(combined);
    }
#if !defined(_WIN32)
    struct stat st {};
    if (::lstat(combined.c_str(), &st) != 0 || !S_ISLNK(st.st_mode)) {
        return storeFormal(combined);
    }
#endif
    std::error_code ec;
    fs::path can = fs::weakly_canonical(fs::path(combined), ec);
    if (!ec) {
        auto u8 = can.generic_u8string();
        return storeFormal(normalizeFsPathKey(std::string(reinterpret_cast<const char*>(u8.data()), u8.size())));
    }
    return storeFormal(combined);
}

std::string canonicalizeFsPath(const std::string& raw, bool checkParentOnly) {
    if (raw.empty()) return "";
    return canonicalizeFsPathFast(lexicalNormFsPath(raw), checkParentOnly);
}

bool pathWithinRootKey(const std::string& p, const std::string& root) {
    if (p.empty() || root.empty()) return false;
    if (root == "/" || (root.size() == 3 && root[1] == ':' && root[2] == '/')) {
        return p.rfind(root, 0) == 0;
    }
    if (p == root) return true;
    return p.size() > root.size() && p.compare(0, root.size(), root) == 0 && p[root.size()] == '/';
}

std::shared_mutex g_forbiddenDirsMutex;
std::vector<std::string> g_extraForbiddenDirs;

bool matchesForbiddenPrefix(const std::string& norm) {
    if (norm.empty()) return false;
    static const char* kBanned[] = { "/tmp", "/var/tmp", "/root/.cache" };
    for (const char* b : kBanned) {
        std::string bs(b);
        if (norm == bs || (norm.size() > bs.size() && norm.compare(0, bs.size(), bs) == 0 && norm[bs.size()] == '/')) {
            return true;
        }
    }
    std::shared_lock<std::shared_mutex> lk(g_forbiddenDirsMutex);
    for (const auto& bs : g_extraForbiddenDirs) {
        if (norm == bs || (norm.size() > bs.size() && norm.compare(0, bs.size(), bs) == 0 && norm[bs.size()] == '/')) {
            return true;
        }
    }
    return false;
}

void pushUniqueStr(std::vector<std::string>& vec, const std::string& val) {
    if (val.empty()) return;
    for (const auto& existing : vec) {
        if (existing == val) return;
    }
    vec.push_back(val);
}

std::string normalizeExecPathKey(const std::string& raw) {
    if (raw.empty()) return "";
    std::string s = raw;
    for (char& c : s) {
        if (c == '\\') c = '/';
    }
    while (s.size() > 1 && s.back() == '/') {
        if (s.size() == 3 && s[1] == ':') break;
        s.pop_back();
    }
#if defined(_WIN32)
    for (char& c : s) {
        if (c >= 'A' && c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
    }
#endif
    return s;
}

std::string canonicalizeExecPath(const std::string& absPath) {
    std::error_code ec;
    fs::path p(absPath);
    fs::path can = fs::weakly_canonical(p, ec);
    if (!ec) {
        auto u8 = can.generic_u8string();
        return normalizeExecPathKey(std::string(reinterpret_cast<const char*>(u8.data()), u8.size()));
    }
    return normalizeExecPathKey(absPath);
}

bool isExecutableFileSimple(const fs::path& p) {
    std::error_code ec;
    if (!fs::is_regular_file(p, ec) || ec) return false;
#if defined(_WIN32)
    return true;
#else
    return ::access(p.c_str(), X_OK) == 0;
#endif
}

std::string resolveProgramFullPath(const std::string& prog, const ExecOptions& o) {
    if (prog.empty()) return "";
    bool hasSlash = (prog.find('/') != std::string::npos || prog.find('\\') != std::string::npos);
    if (hasSlash) {
        fs::path p(prog);
        if (!p.is_absolute()) {
            std::error_code ec;
            fs::path base = o.cwd.empty() ? fs::current_path(ec) : fs::path(o.cwd);
            p = (base / p).lexically_normal();
        }
        auto u8 = p.generic_u8string();
        return normalizeExecPathKey(std::string(reinterpret_cast<const char*>(u8.data()), u8.size()));
    }
    std::string pathEnv;
    auto it = o.env.find("PATH");
    if (it != o.env.end()) {
        pathEnv = it->second;
    } else if (!o.clean_env) {
        const char* hostP = std::getenv("PATH");
        if (hostP) pathEnv = hostP;
    }
    if (pathEnv.empty()) return "";
#if defined(_WIN32)
    const char sep = ';';
    const std::vector<std::string> exts = {"", ".exe", ".cmd", ".bat"};
#else
    const char sep = ':';
    const std::vector<std::string> exts = {""};
#endif
    std::size_t start = 0;
    while (start <= pathEnv.size()) {
        std::size_t pos = pathEnv.find(sep, start);
        std::string dir = pathEnv.substr(start, pos == std::string::npos ? std::string::npos : pos - start);
        if (!dir.empty()) {
            for (const auto& ext : exts) {
                fs::path cand = fs::path(dir) / (prog + ext);
                if (isExecutableFileSimple(cand)) {
                    auto u8 = cand.generic_u8string();
                    return normalizeExecPathKey(std::string(reinterpret_cast<const char*>(u8.data()), u8.size()));
                }
            }
        }
        if (pos == std::string::npos) break;
        start = pos + 1;
    }
    return "";
}

bool isRegisteredUnlocked(const std::string& resolvedFull, const std::string& canonFull) {
    if (resolvedFull.empty()) return false;
    if (g_allowedByExact.find(resolvedFull) != g_allowedByExact.end()) return true;
    if (!canonFull.empty() && g_allowedByCanon.find(canonFull) != g_allowedByCanon.end()) return true;
    return false;
}

void assertExecutableRegistered(const char* api, const ExecOptions& o) {
    if (o.argv.empty()) return;
    if (!o.cwd.empty()) assertNotForbiddenHostPath("Process::cwd", o.cwd);
    if (!o.log.empty()) assertNotForbiddenHostPath("Process::log", o.log);
    for (const char* envK : {"TMPDIR", "TEMP", "TMP", "XDG_CACHE_HOME"}) {
        auto eit = o.env.find(envK);
        if (eit != o.env.end() && !eit->second.empty()) {
            assertNotForbiddenHostPath(envK, eit->second);
        }
    }
    std::string resolved = resolveProgramFullPath(o.argv[0], o);
    if (!resolved.empty()) {
        assertNotForbiddenHostPath(api, resolved);
    }
    std::string canon = resolved.empty() ? "" : canonicalizeExecPath(resolved);
    if (!canon.empty()) {
        assertNotForbiddenHostPath(api, canon);
    }

    std::lock_guard<std::mutex> lk(g_allowlistMutex);
    g_observedExecutions.push_back(resolved.empty() ? o.argv[0] : resolved);

    if (!g_execAllowlistEnforced.load(std::memory_order_acquire)) {
        return;
    }
    auto abortUnregistered = [&](const std::string& rawTok, const std::string& resP, const std::string& canP, const char* note) {
        std::fprintf(stderr,
            "FATAL [E_UNREGISTERED_EXECUTABLE]: C++20 microkernel aborted execution of unregistered command!\n"
            "  api            : %s (%s)\n"
            "  raw_argv       : %s\n"
            "  resolved_path  : %s\n"
            "  canonical_path : %s\n"
            "  registered_cnt : %zu\n",
            api, note,
            rawTok.c_str(),
            resP.empty() ? "<UNRESOLVED>" : resP.c_str(),
            canP.empty() ? "<UNRESOLVED>" : canP.c_str(),
            g_allowedByExact.size());
        std::fflush(stderr);
        std::abort();
    };

    if (!isRegisteredUnlocked(resolved, canon)) {
        abortUnregistered(o.argv[0], resolved, canon, "primary executable not registered by full path");
    }

    // Also inspect `env` wrapper invocations (e.g. `/usr/bin/env <target>`) so an
    // unregistered command cannot hide behind an indirection wrapper!
    std::string base = fs::path(resolved).filename().string();
#if defined(_WIN32)
    for (char& c : base) if (c >= 'A' && c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
#endif
    if (base == "env" || base == "env.exe") {
        for (std::size_t i = 1; i < o.argv.size(); ++i) {
            const std::string& tok = o.argv[i];
            if (tok == "--") {
                if (i + 1 < o.argv.size()) {
                    std::string wr = resolveProgramFullPath(o.argv[i + 1], o);
                    std::string wc = wr.empty() ? "" : canonicalizeExecPath(wr);
                    if (!isRegisteredUnlocked(wr, wc)) {
                        abortUnregistered(o.argv[i + 1], wr, wc, "wrapped target after env -- not registered");
                    }
                }
                break;
            }
            if (tok == "-S" || tok == "--split-string" || tok.rfind("-S", 0) == 0 ||
                tok.rfind("--split-string=", 0) == 0) {
                abortUnregistered(tok, "", "", "env -S/--split-string is forbidden under full-path executable allowlist");
            }
            if (tok == "-u" || tok == "--unset" || tok == "-C" || tok == "--chdir") {
                ++i;  // skip flag's value operand so the actual wrapped command is inspected
                continue;
            }
            if (!tok.empty() && tok[0] == '-') continue;
            if (tok.find('=') != std::string::npos) continue;
            std::string wr = resolveProgramFullPath(tok, o);
            std::string wc = wr.empty() ? "" : canonicalizeExecPath(wr);
            if (!isRegisteredUnlocked(wr, wc)) {
                abortUnregistered(tok, wr, wc, "wrapped target after env not registered");
            }
            break;
        }
    }
}

void installKernelNoSpawnGuard() {
#if defined(_WIN32)
    HANDLE hJob = CreateJobObjectW(nullptr, nullptr);
    if (hJob) {
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION jeli{};
        jeli.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_ACTIVE_PROCESS;
        jeli.BasicLimitInformation.ActiveProcessLimit = 1;
        if (SetInformationJobObject(hJob, JobObjectExtendedLimitInformation, &jeli, sizeof(jeli)) &&
            AssignProcessToJobObject(hJob, GetCurrentProcess())) {
            g_formalJobHandle = hJob;
            g_formalKernelGuard = "win32-job-object(ActiveProcessLimit=1)";
            return;
        }
        CloseHandle(hJob);
    }
    g_formalKernelGuard = "win32-job-object(nested-or-restricted)+cpp-abort";
#elif defined(__linux__)
#if defined(SECCOMP_RET_KILL_PROCESS)
    constexpr uint32_t kKillAction = SECCOMP_RET_KILL_PROCESS;
#else
    constexpr uint32_t kKillAction = SECCOMP_RET_KILL;
#endif
#if defined(__BYTE_ORDER__) && defined(__ORDER_BIG_ENDIAN__) && (__BYTE_ORDER__ == __ORDER_BIG_ENDIAN__)
    constexpr uint32_t kCloneFlagsLowOffset = static_cast<uint32_t>(offsetof(struct seccomp_data, args[0]) + 4);
#else
    constexpr uint32_t kCloneFlagsLowOffset = static_cast<uint32_t>(offsetof(struct seccomp_data, args[0]));
#endif
#ifndef CLONE_THREAD
    constexpr uint32_t kCloneThreadFlag = 0x00010000U;
#else
    constexpr uint32_t kCloneThreadFlag = static_cast<uint32_t>(CLONE_THREAD);
#endif
    std::vector<struct sock_filter> prog;
#if defined(__x86_64__)
    constexpr uint32_t kAuditArch = AUDIT_ARCH_X86_64;
#elif defined(__aarch64__)
    constexpr uint32_t kAuditArch = AUDIT_ARCH_AARCH64;
#elif defined(__riscv) && (__riscv_xlen == 64) && defined(AUDIT_ARCH_RISCV64)
    constexpr uint32_t kAuditArch = AUDIT_ARCH_RISCV64;
#else
    constexpr uint32_t kAuditArch = 0;
#endif
    if (kAuditArch != 0) {
        prog.push_back(BPF_STMT(BPF_LD | BPF_W | BPF_ABS, static_cast<uint32_t>(offsetof(struct seccomp_data, arch))));
        prog.push_back(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, kAuditArch, 1, 0));
        prog.push_back(BPF_STMT(BPF_RET | BPF_K, kKillAction));
    }
    prog.push_back(BPF_STMT(BPF_LD | BPF_W | BPF_ABS, static_cast<uint32_t>(offsetof(struct seccomp_data, nr))));

    auto banSyscall = [&](uint32_t nr) {
        prog.push_back(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, nr, 0, 1));
        prog.push_back(BPF_STMT(BPF_RET | BPF_K, kKillAction));
    };
#ifdef SYS_execve
    banSyscall(static_cast<uint32_t>(SYS_execve));
#endif
#ifdef SYS_execveat
    banSyscall(static_cast<uint32_t>(SYS_execveat));
#endif
#ifdef SYS_fork
    banSyscall(static_cast<uint32_t>(SYS_fork));
#endif
#ifdef SYS_vfork
    banSyscall(static_cast<uint32_t>(SYS_vfork));
#endif
#ifdef SYS_clone3
    // Return ENOSYS on clone3 so glibc pthread_create falls back to SYS_clone (where
    // CLONE_THREAD is verified), while any non-thread fork/posix_spawn fallback is KILLED.
    prog.push_back(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, static_cast<uint32_t>(SYS_clone3), 0, 1));
    prog.push_back(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | (static_cast<uint32_t>(ENOSYS) & SECCOMP_RET_DATA)));
#endif
#ifdef SYS_clone
    // Allow thread creation (`CLONE_THREAD`) while killing any process fork/spawn via `clone`.
    prog.push_back(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, static_cast<uint32_t>(SYS_clone), 0, 3));
    prog.push_back(BPF_STMT(BPF_LD | BPF_W | BPF_ABS, kCloneFlagsLowOffset));
    prog.push_back(BPF_JUMP(BPF_JMP | BPF_JSET | BPF_K, kCloneThreadFlag, 1, 0));
    prog.push_back(BPF_STMT(BPF_RET | BPF_K, kKillAction));
#endif
    prog.push_back(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW));

    struct sock_fprog fprog {};
    fprog.len = static_cast<unsigned short>(prog.size());
    fprog.filter = prog.data();

    if (::prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) == 0 &&
        ::prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &fprog) == 0) {
        g_formalKernelGuard = "linux-seccomp-bpf(KILL:execve,execveat,fork,vfork,clone3,non-thread-clone)";
    } else {
        g_formalKernelGuard = "linux-seccomp-bpf(unavailable;cpp-abort-active)";
    }
#else
    g_formalKernelGuard = "posix-cpp-abort-latch";
#endif
}

void assertNotFormalNoExec(const char* api, const std::vector<std::string>& argv) {
    if (g_formalNoExecMode.load(std::memory_order_acquire)) {
        std::fprintf(stderr,
            "FATAL [E_FORMAL_REAL_PROCESS_FORBIDDEN]: C++20 microkernel aborted real process spawn in %s "
            "(argv[0]='%s') during formal verification! Port/plugin failed to short-circuit execution.\n",
            api, argv.empty() ? "<empty>" : argv[0].c_str());
        std::fflush(stderr);
        std::abort();
    }
}

#if defined(_WIN32)

// Non-blocking async pipe writer for Windows so `writeChannel` NEVER blocks the
// coordinator event loop when a child's anonymous pipe buffer is full.
struct WinAsyncWriter {
    std::mutex mu;
    std::condition_variable cv;
    std::string queue;
    HANDLE hPipe = nullptr;
    bool closeRequested = false;
    bool closed = false;
    bool broken = false;
    static constexpr std::size_t kMaxQueueBytes = 2 * 1024 * 1024;

    explicit WinAsyncWriter(HANDLE h) : hPipe(h) {}

    static std::shared_ptr<WinAsyncWriter> create(HANDLE h) {
        if (!h) return nullptr;
        auto w = std::make_shared<WinAsyncWriter>(h);
        std::thread([w]() {
            while (true) {
                std::string chunk;
                HANDLE pipe = nullptr;
                {
                    std::unique_lock<std::mutex> lk(w->mu);
                    w->cv.wait(lk, [&]() { return !w->queue.empty() || w->closeRequested || w->broken; });
                    if (w->broken) break;
                    if (!w->queue.empty()) {
                        chunk.swap(w->queue);
                        pipe = w->hPipe;
                    } else if (w->closeRequested) {
                        break;
                    }
                }
                if (!chunk.empty() && pipe) {
                    std::size_t off = 0;
                    while (off < chunk.size()) {
                        DWORD written = 0;
                        DWORD toWrite = static_cast<DWORD>(std::min<std::size_t>(chunk.size() - off, 65536));
                        if (!WriteFile(pipe, chunk.data() + off, toWrite, &written, nullptr) || written == 0) {
                            std::lock_guard<std::mutex> lk(w->mu);
                            w->broken = true;
                            break;
                        }
                        off += written;
                    }
                }
            }
            std::lock_guard<std::mutex> lk(w->mu);
            if (w->hPipe) {
                CloseHandle(w->hPipe);
                w->hPipe = nullptr;
            }
            w->closed = true;
        }).detach();
        return w;
    }

    bool enqueue(const char* data, std::size_t len, std::size_t& outWritten) {
        outWritten = 0;
        std::lock_guard<std::mutex> lk(mu);
        if (broken || closeRequested || closed || !hPipe) return false;
        if (queue.size() >= kMaxQueueBytes) {
            outWritten = 0;  // backpressure: caller retries later without blocking
            return true;
        }
        std::size_t room = kMaxQueueBytes - queue.size();
        std::size_t take = std::min(len, room);
        queue.append(data, take);
        outWritten = take;
        cv.notify_one();
        return true;
    }

    void requestClose() {
        std::lock_guard<std::mutex> lk(mu);
        closeRequested = true;
        cv.notify_one();
    }
};

struct WinChannel {
    int64_t id = -1;
    DWORD pid = 0;
    HANDLE hProc = nullptr;
    HANDLE hJob = nullptr;
    std::shared_ptr<WinAsyncWriter> stdinWriter;
    HANDLE hStdoutR = nullptr;
    HANDLE hStderrR = nullptr;
    HANDLE hCtrlOutR = nullptr;
    std::shared_ptr<WinAsyncWriter> ctrlInWriter;
    bool exited = false;
    int exitCode = 0;
};

std::unordered_map<int64_t, WinChannel> g_channels;
std::unordered_map<int64_t, HANDLE> g_locks;

std::wstring toWide(const std::string& s) {
    if (s.empty()) return L"";
    int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), nullptr, 0);
    if (n <= 0) return L"";
    std::wstring w(static_cast<std::size_t>(n), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), w.data(), n);
    return w;
}

std::wstring quoteWinArg(const std::string& arg) {
    std::wstring w = toWide(arg);
    if (w.empty()) return L"\"\"";
    bool needQuote = false;
    for (wchar_t c : w) {
        if (c == L' ' || c == L'\t' || c == L'"' || c == L'\n') {
            needQuote = true;
            break;
        }
    }
    if (!needQuote) return w;
    std::wstring out = L"\"";
    std::size_t bs = 0;
    for (wchar_t c : w) {
        if (c == L'\\') {
            bs++;
        } else if (c == L'"') {
            out.append(bs * 2 + 1, L'\\');
            out.push_back(L'"');
            bs = 0;
        } else {
            if (bs > 0) {
                out.append(bs, L'\\');
                bs = 0;
            }
            out.push_back(c);
        }
    }
    if (bs > 0) out.append(bs * 2, L'\\');
    out.push_back(L'"');
    return out;
}

struct WinCaseInsensitiveLess {
    bool operator()(const std::string& a, const std::string& b) const {
        return _stricmp(a.c_str(), b.c_str()) < 0;
    }
};

std::wstring buildWinEnvBlock(const std::map<std::string, std::string>& overrides, bool cleanEnv,
                              std::string& outPath) {
    std::map<std::string, std::string, WinCaseInsensitiveLess> merged;
    if (!cleanEnv) {
        std::lock_guard<std::mutex> lock(g_envMutex);
        LPWCH envStrs = GetEnvironmentStringsW();
        if (envStrs) {
            for (const wchar_t* p = envStrs; *p != L'\0'; ) {
                std::size_t len = std::wcslen(p);
                int utf8Len = WideCharToMultiByte(CP_UTF8, 0, p, static_cast<int>(len), nullptr, 0, nullptr, nullptr);
                if (utf8Len > 0) {
                    std::string s(static_cast<std::size_t>(utf8Len), '\0');
                    WideCharToMultiByte(CP_UTF8, 0, p, static_cast<int>(len), s.data(), utf8Len, nullptr, nullptr);
                    std::size_t eq = s.find('=');
                    if (eq != std::string::npos && eq > 0) {
                        merged[s.substr(0, eq)] = s.substr(eq + 1);
                    }
                }
                p += len + 1;
            }
            FreeEnvironmentStringsW(envStrs);
        }
    }
    for (const auto& [k, v] : overrides) {
        merged[k] = v;
    }
    outPath.clear();
    auto pit = merged.find("PATH");
    if (pit != merged.end()) {
        outPath = pit->second;
    }
    std::wstring block;
    for (const auto& [k, v] : merged) {
        block += toWide(k);
        block.push_back(L'=');
        block += toWide(v);
        block.push_back(L'\0');
    }
    if (block.empty()) block.push_back(L'\0');
    block.push_back(L'\0');
    return block;
}

std::string resolveWinProgram(const std::string& prog, const std::string& pathEnv, bool cleanEnv) {
    if (prog.empty()) return "";
    if (prog.find('/') != std::string::npos || prog.find('\\') != std::string::npos) {
        return prog;
    }
    if (pathEnv.empty()) {
        // Boundary #13 / AC-005: Empty PATH = strictly 0 search dirs (NEVER fall back to `.` or `/usr/bin` or System32).
        return "";
    }
    static const char* kExts[] = {"", ".exe", ".cmd", ".bat"};
    std::size_t start = 0;
    while (start <= pathEnv.size()) {
        std::size_t pos = pathEnv.find(';', start);
        std::string dir = pathEnv.substr(start, pos == std::string::npos ? std::string::npos : pos - start);
        if (!dir.empty()) {
            for (const char* ext : kExts) {
                fs::path cand = fs::path(toWide(dir)) / toWide(prog + ext);
                std::error_code ec;
                if (fs::is_regular_file(cand, ec) && !ec) {
                    auto u8 = cand.generic_u8string();
                    return std::string(reinterpret_cast<const char*>(u8.data()), u8.size());
                }
            }
        }
        if (pos == std::string::npos) break;
        start = pos + 1;
    }
    // Boundary #13 / AC-005: NEVER fall back to bare `prog` when not found in PATH.
    return "";
}

bool spawnWinProcess(const ExecOptions& o, bool asChannel, WinChannel& outCh) {
    if (o.argv.empty()) return false;

    SECURITY_ATTRIBUTES sa{};
    sa.nLength = sizeof(sa);
    sa.bInheritHandle = TRUE;

    HANDLE hInR = nullptr, hInW = nullptr;
    HANDLE hOutR = nullptr, hOutW = nullptr;
    HANDLE hErrR = nullptr, hErrW = nullptr;
    HANDLE hCtrlInR = nullptr, hCtrlInW = nullptr;
    HANDLE hCtrlOutR = nullptr, hCtrlOutW = nullptr;
    HANDLE hLog = INVALID_HANDLE_VALUE;
    HANDLE hNull = INVALID_HANDLE_VALUE;

    auto cleanupAll = [&]() {
        if (hInR) CloseHandle(hInR);
        if (hInW) CloseHandle(hInW);
        if (hOutR) CloseHandle(hOutR);
        if (hOutW) CloseHandle(hOutW);
        if (hErrR) CloseHandle(hErrR);
        if (hErrW) CloseHandle(hErrW);
        if (hCtrlInR) CloseHandle(hCtrlInR);
        if (hCtrlInW) CloseHandle(hCtrlInW);
        if (hCtrlOutR) CloseHandle(hCtrlOutR);
        if (hCtrlOutW) CloseHandle(hCtrlOutW);
        if (hLog != INVALID_HANDLE_VALUE) CloseHandle(hLog);
        if (hNull != INVALID_HANDLE_VALUE) CloseHandle(hNull);
    };

    STARTUPINFOW si{};
    si.cb = sizeof(si);
    bool inheritHandles = false;

    std::map<std::string, std::string> envMap = o.env;

    if (asChannel || o.capture) {
        if (asChannel && o.pipe_stdin) {
            if (!CreatePipe(&hInR, &hInW, &sa, 0)) { cleanupAll(); return false; }
            SetHandleInformation(hInW, HANDLE_FLAG_INHERIT, 0);
        }
        if ((asChannel && o.pipe_stdout) || o.capture) {
            if (!CreatePipe(&hOutR, &hOutW, &sa, 0)) { cleanupAll(); return false; }
            SetHandleInformation(hOutR, HANDLE_FLAG_INHERIT, 0);
        }
        if ((asChannel && o.pipe_stderr) || (o.capture && !o.merge_stderr)) {
            if (!CreatePipe(&hErrR, &hErrW, &sa, 0)) { cleanupAll(); return false; }
            SetHandleInformation(hErrR, HANDLE_FLAG_INHERIT, 0);
        }
        if (asChannel && o.pipe_ctrl) {
            if (!CreatePipe(&hCtrlInR, &hCtrlInW, &sa, 0)) { cleanupAll(); return false; }
            SetHandleInformation(hCtrlInW, HANDLE_FLAG_INHERIT, 0);
            if (!CreatePipe(&hCtrlOutR, &hCtrlOutW, &sa, 0)) { cleanupAll(); return false; }
            SetHandleInformation(hCtrlOutR, HANDLE_FLAG_INHERIT, 0);
            envMap["GCPKG_CTRL_READ_HANDLE"] = std::to_string(reinterpret_cast<uintptr_t>(hCtrlInR));
            envMap["GCPKG_CTRL_WRITE_HANDLE"] = std::to_string(reinterpret_cast<uintptr_t>(hCtrlOutW));
        }
        si.dwFlags |= STARTF_USESTDHANDLES;
        si.hStdInput = hInR ? hInR : GetStdHandle(STD_INPUT_HANDLE);
        si.hStdOutput = hOutW ? hOutW : GetStdHandle(STD_OUTPUT_HANDLE);
        si.hStdError = o.merge_stderr ? si.hStdOutput : (hErrW ? hErrW : GetStdHandle(STD_ERROR_HANDLE));
        inheritHandles = true;
    } else if (!o.log.empty()) {
        std::wstring logW = toWide(o.log);
        hLog = CreateFileW(logW.c_str(), FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE,
                           &sa, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (hLog == INVALID_HANDLE_VALUE) { cleanupAll(); return false; }
        si.dwFlags |= STARTF_USESTDHANDLES;
        si.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
        si.hStdOutput = hLog;
        si.hStdError = hLog;
        inheritHandles = true;
    } else if (o.quiet) {
        hNull = CreateFileW(L"NUL", GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
                            &sa, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (hNull != INVALID_HANDLE_VALUE) {
            si.dwFlags |= STARTF_USESTDHANDLES;
            si.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
            si.hStdOutput = hNull;
            si.hStdError = hNull;
            inheritHandles = true;
        }
    }

    std::string pathEnv;
    std::wstring envBlock = buildWinEnvBlock(envMap, o.clean_env, pathEnv);
    std::string resolved = resolveWinProgram(o.argv[0], pathEnv, o.clean_env);
    if (resolved.empty()) { cleanupAll(); return false; }

    std::wstring cmdline = quoteWinArg(resolved);
    for (std::size_t i = 1; i < o.argv.size(); ++i) {
        cmdline.push_back(L' ');
        cmdline += quoteWinArg(o.argv[i]);
    }
    std::wstring cwdW = o.cwd.empty() ? L"" : toWide(o.cwd);

    PROCESS_INFORMATION pi{};
    DWORD flags = CREATE_UNICODE_ENVIRONMENT | CREATE_SUSPENDED |
                  (o.new_pgroup ? CREATE_NEW_PROCESS_GROUP : 0);
    BOOL ok = CreateProcessW(
        nullptr, cmdline.data(), nullptr, nullptr, inheritHandles ? TRUE : FALSE,
        flags, envBlock.data(), cwdW.empty() ? nullptr : cwdW.c_str(), &si, &pi);

    if (hInR) CloseHandle(hInR);
    if (hOutW) CloseHandle(hOutW);
    if (hErrW) CloseHandle(hErrW);
    if (hCtrlInR) CloseHandle(hCtrlInR);
    if (hCtrlOutW) CloseHandle(hCtrlOutW);
    if (hLog != INVALID_HANDLE_VALUE) CloseHandle(hLog);
    if (hNull != INVALID_HANDLE_VALUE) CloseHandle(hNull);

    if (!ok) {
        if (hInW) CloseHandle(hInW);
        if (hOutR) CloseHandle(hOutR);
        if (hErrR) CloseHandle(hErrR);
        if (hCtrlInW) CloseHandle(hCtrlInW);
        if (hCtrlOutR) CloseHandle(hCtrlOutR);
        return false;
    }

    HANDLE hJob = CreateJobObjectW(nullptr, nullptr);
    if (hJob) {
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION jeli{};
        jeli.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
        if (o.limits.memory_mb > 0) {
            jeli.BasicLimitInformation.LimitFlags |= JOB_OBJECT_LIMIT_PROCESS_MEMORY;
            jeli.ProcessMemoryLimit = static_cast<SIZE_T>(o.limits.memory_mb) * 1024u * 1024u;
        }
        if (o.limits.max_pids > 0) {
            jeli.BasicLimitInformation.LimitFlags |= JOB_OBJECT_LIMIT_ACTIVE_PROCESS;
            jeli.BasicLimitInformation.ActiveProcessLimit = static_cast<DWORD>(o.limits.max_pids);
        }
        if (o.limits.cpu_seconds > 0) {
            jeli.BasicLimitInformation.LimitFlags |= JOB_OBJECT_LIMIT_PROCESS_TIME;
            // 100-nanosecond intervals
            jeli.BasicLimitInformation.PerProcessUserTimeLimit.QuadPart =
                static_cast<LONGLONG>(o.limits.cpu_seconds) * 10000000LL;
        }
        SetInformationJobObject(hJob, JobObjectExtendedLimitInformation, &jeli, sizeof(jeli));
        AssignProcessToJobObject(hJob, pi.hProcess);
    }
    ResumeThread(pi.hThread);
    CloseHandle(pi.hThread);

    outCh.pid = pi.dwProcessId;
    outCh.hProc = pi.hProcess;
    outCh.hJob = hJob;
    outCh.stdinWriter = WinAsyncWriter::create(hInW);
    outCh.hStdoutR = hOutR;
    outCh.hStderrR = hErrR;
    outCh.hCtrlOutR = hCtrlOutR;
    outCh.ctrlInWriter = WinAsyncWriter::create(hCtrlInW);
    return true;
}

void closeWinChannelHandles(WinChannel& ch) {
    if (ch.stdinWriter) { ch.stdinWriter->requestClose(); ch.stdinWriter.reset(); }
    if (ch.hStdoutR) { CloseHandle(ch.hStdoutR); ch.hStdoutR = nullptr; }
    if (ch.hStderrR) { CloseHandle(ch.hStderrR); ch.hStderrR = nullptr; }
    if (ch.hCtrlOutR) { CloseHandle(ch.hCtrlOutR); ch.hCtrlOutR = nullptr; }
    if (ch.ctrlInWriter) { ch.ctrlInWriter->requestClose(); ch.ctrlInWriter.reset(); }
    if (ch.hJob) { CloseHandle(ch.hJob); ch.hJob = nullptr; }
    if (ch.hProc) { CloseHandle(ch.hProc); ch.hProc = nullptr; }
}

// Lazy background stdin reader for Windows: uniformly supports Windows Console,
// Named Pipes, MSYS2 PTYs, and Redirected Files without PeekNamedPipe/Console mismatch.
struct WinStdinState {
    std::mutex mu;
    std::string buf;
    bool eof = false;
    bool started = false;
};

WinStdinState& winStdin() {
    static WinStdinState st;
    return st;
}

void ensureWinStdinStarted() {
    auto& st = winStdin();
    std::lock_guard<std::mutex> lock(st.mu);
    if (st.started) return;
    st.started = true;
    std::thread([&st]() {
        HANDLE hIn = GetStdHandle(STD_INPUT_HANDLE);
        if (!hIn || hIn == INVALID_HANDLE_VALUE) {
            std::lock_guard<std::mutex> lk(st.mu);
            st.eof = true;
            return;
        }
        char tmp[4096];
        while (true) {
            DWORD got = 0;
            BOOL ok = ReadFile(hIn, tmp, sizeof(tmp), &got, nullptr);
            std::lock_guard<std::mutex> lk(st.mu);
            if (!ok || got == 0) {
                st.eof = true;
                return;
            }
            st.buf.append(tmp, got);
        }
    }).detach();
}

#else  // POSIX

struct PosixChannel {
    int64_t id = -1;
    pid_t pid = -1;
    pid_t pgid = -1;
    int stdinFd = -1;
    int stdoutFd = -1;
    int stderrFd = -1;
    int ctrlOutFd = -1;
    int ctrlInFd = -1;
    bool exited = false;
    int exitCode = 0;
};

std::unordered_map<int64_t, PosixChannel> g_channels;
std::unordered_map<int64_t, int> g_locks;

void closeFd(int& fd) {
    if (fd >= 0) {
        ::close(fd);
        fd = -1;
    }
}

void writeAllStderr(const char* msg) {
    if (!msg) return;
    std::size_t len = std::strlen(msg);
    std::size_t off = 0;
    while (off < len) {
        ssize_t n = ::write(STDERR_FILENO, msg + off, len - off);
        if (n < 0) {
            if (errno == EINTR) continue;
            break;
        }
        if (n == 0) break;
        off += static_cast<std::size_t>(n);
    }
}

bool retryDup2(int oldfd, int newfd) {
    if (oldfd == newfd) {
        ::fcntl(newfd, F_SETFD, 0);
        return true;
    }
    while (::dup2(oldfd, newfd) < 0) {
        if (errno != EINTR) return false;
    }
    return true;
}

bool createCloexecPipe(int pipefd[2]) {
#if defined(__linux__)
    return ::pipe2(pipefd, O_CLOEXEC) == 0;
#else
    if (::pipe(pipefd) != 0) return false;
    ::fcntl(pipefd[0], F_SETFD, FD_CLOEXEC);
    ::fcntl(pipefd[1], F_SETFD, FD_CLOEXEC);
    return true;
#endif
}

void setNonBlocking(int fd) {
    if (fd < 0) return;
    int flags = ::fcntl(fd, F_GETFL, 0);
    if (flags >= 0) {
        ::fcntl(fd, F_SETFL, flags | O_NONBLOCK);
    }
}

// Build child environment BEFORE fork(). When `cleanEnv == true`, NEVER inherits host environ
// and NEVER falls back to `/usr/bin` when PATH is absent or empty!
std::vector<std::string> buildMergedEnv(const std::map<std::string, std::string>& overrides,
                                        bool cleanEnv, std::string& outPath) {
    std::unordered_map<std::string, std::string> merged;
    if (!cleanEnv) {
        std::lock_guard<std::mutex> lock(g_envMutex);
        if (environ) {
            for (char** ep = environ; *ep != nullptr; ++ep) {
                const char* entry = *ep;
                const char* eq = std::strchr(entry, '=');
                if (eq && eq > entry) {
                    merged.emplace(std::string(entry, static_cast<std::size_t>(eq - entry)),
                                   std::string(eq + 1));
                }
            }
        }
    }
    for (const auto& [k, v] : overrides) {
        merged[k] = v;
    }
    auto pit = merged.find("PATH");
    if (pit != merged.end()) {
        outPath = pit->second;
    } else {
        // Boundary #13 / AC-005: Absent/empty PATH => strictly 0 search dirs (NEVER inject `/usr/bin`).
        outPath.clear();
    }
    std::vector<std::string> result;
    result.reserve(merged.size());
    for (const auto& [k, v] : merged) {
        std::string item;
        item.reserve(k.size() + 1 + v.size());
        item += k;
        item.push_back('=');
        item += v;
        result.push_back(std::move(item));
    }
    return result;
}

bool isExecutableFile(const std::string& p) {
    struct stat st {};
    if (::stat(p.c_str(), &st) != 0) return false;
    if (!S_ISREG(st.st_mode)) return false;
    return ::access(p.c_str(), X_OK) == 0;
}

// Resolve `prog` against `pathEnv` BEFORE fork(). Empty `pathEnv` => strictly 0 search dirs
// (never searches `.`, never falls back to `/usr/bin`).
std::string resolveProgram(const std::string& prog, const std::string& pathEnv,
                           const std::string& cwd, bool cleanEnv) {
    if (prog.empty()) return "";
    if (prog.find('/') != std::string::npos) {
        return prog;
    }
    if (pathEnv.empty()) {
        // Boundary #13 / AC-005: Empty PATH = strictly 0 search dirs (NEVER fall back to `.` or `/usr/bin` or System32).
        return "";
    }
    std::size_t start = 0;
    while (start <= pathEnv.size()) {
        std::size_t pos = pathEnv.find(':', start);
        std::string dir = pathEnv.substr(
            start, pos == std::string::npos ? std::string::npos : pos - start);
        if (!dir.empty()) {
            if (dir == "." && !cwd.empty()) {
                std::string checkPath = cwd;
                if (checkPath.back() != '/') checkPath.push_back('/');
                checkPath += prog;
                if (isExecutableFile(checkPath)) {
                    return "./" + prog;
                }
            } else {
                std::string cand = dir;
                if (cand.back() != '/') cand.push_back('/');
                cand += prog;
                if (isExecutableFile(cand)) {
                    return cand;
                }
            }
        }
        if (pos == std::string::npos) break;
        start = pos + 1;
    }
    // Boundary #13 / AC-005: NEVER fall back to bare `prog` when not found in PATH.
    return "";
}

int decodeWaitStatus(int status) {
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return 124;
}

void applyPosixLimits(const ProcessLimits& lim) {
    auto setLim = [](int res, uint64_t val) {
        struct rlimit rl {};
        if (::getrlimit(res, &rl) == 0) {
            rlim_t target = static_cast<rlim_t>(val);
            if (rl.rlim_max != RLIM_INFINITY && target > rl.rlim_max) {
                target = rl.rlim_max;
            }
            rl.rlim_cur = target;
            rl.rlim_max = target;
            ::setrlimit(res, &rl);
        }
    };
    if (lim.memory_mb > 0) {
        setLim(RLIMIT_AS, static_cast<uint64_t>(lim.memory_mb) * 1024ULL * 1024ULL);
    }
    if (lim.cpu_seconds > 0) {
        setLim(RLIMIT_CPU, static_cast<uint64_t>(lim.cpu_seconds));
    }
    if (lim.max_fds > 0) {
        setLim(RLIMIT_NOFILE, static_cast<uint64_t>(lim.max_fds));
    }
#ifdef RLIMIT_NPROC
    if (lim.max_pids > 0) {
        setLim(RLIMIT_NPROC, static_cast<uint64_t>(lim.max_pids));
    }
#endif
}

#endif

}  // namespace

// ---------------------------------------------------------------- execute ----

ExecResult execute(const ExecOptions& o) {
    assertNotFormalNoExec("Process::execute", o.argv);
    assertExecutableRegistered("Process::execute", o);
    ExecResult result;
    if (o.argv.empty()) {
        result.code = 127;
        return result;
    }

#if defined(_WIN32)
    WinChannel ch;
    if (!spawnWinProcess(o, false, ch)) {
        result.code = 127;
        return result;
    }
    if (o.capture) {
        std::thread errThread;
        if (ch.hStderrR) {
            errThread = std::thread([&]() {
                char buf[8192];
                DWORD got = 0;
                while (ReadFile(ch.hStderrR, buf, sizeof(buf), &got, nullptr) && got > 0) {
                    result.err.append(buf, got);
                }
            });
        }
        if (ch.hStdoutR) {
            char buf[8192];
            DWORD got = 0;
            while (ReadFile(ch.hStdoutR, buf, sizeof(buf), &got, nullptr) && got > 0) {
                result.out.append(buf, got);
            }
        }
        if (errThread.joinable()) errThread.join();
    }
    while (WaitForSingleObject(ch.hProc, 50) == WAIT_TIMEOUT) {
        if (isInterrupted()) {
            if (ch.hJob) TerminateJobObject(ch.hJob, 130);
            else TerminateProcess(ch.hProc, 130);
            WaitForSingleObject(ch.hProc, 2000);
            break;
        }
    }
    DWORD exitCode = 124;
    if (GetExitCodeProcess(ch.hProc, &exitCode)) {
        result.code = static_cast<int>(exitCode);
    }
    closeWinChannelHandles(ch);
    return result;
#else
    std::string pathEnv;
    std::vector<std::string> envStrings = buildMergedEnv(o.env, o.clean_env, pathEnv);
    std::vector<char*> envp;
    envp.reserve(envStrings.size() + 1);
    for (auto& s : envStrings) envp.push_back(const_cast<char*>(s.c_str()));
    envp.push_back(nullptr);

    std::string resolvedProg = resolveProgram(o.argv[0], pathEnv, o.cwd, o.clean_env);
    if (resolvedProg.empty()) {
        result.code = 127;
        result.err = "gcpkg: executable '" + o.argv[0] + "' not found in clean_env PATH\n";
        return result;
    }
    std::vector<char*> av;
    av.reserve(o.argv.size() + 1);
    for (const auto& arg : o.argv) av.push_back(const_cast<char*>(arg.c_str()));
    av.push_back(nullptr);

    const char* cwdStr = o.cwd.empty() ? nullptr : o.cwd.c_str();
    const char* logStr = o.log.empty() ? nullptr : o.log.c_str();
    const char* progStr = resolvedProg.c_str();

    std::string chdirErr = "gcpkg: chdir failed: " + o.cwd + "\n";
    std::string logErr = "gcpkg: cannot open log file: " + o.log + "\n";
    std::string execErr = "gcpkg: cannot execute '" + o.argv[0] + "'\n";

    int outPipe[2] = {-1, -1};
    int errPipe[2] = {-1, -1};
    if (o.capture) {
        if (!createCloexecPipe(outPipe)) {
            result.code = 125;
            return result;
        }
        if (!o.merge_stderr && !createCloexecPipe(errPipe)) {
            closeFd(outPipe[0]);
            closeFd(outPipe[1]);
            result.code = 125;
            return result;
        }
    }

    pid_t parentPid = ::getpid();
    pid_t pid = ::fork();
    if (pid < 0) {
        closeFd(outPipe[0]); closeFd(outPipe[1]);
        closeFd(errPipe[0]); closeFd(errPipe[1]);
        result.code = 125;
        return result;
    }

    if (pid == 0) {
        // Restore default signal dispositions so children never inherit SIG_IGN for SIGPIPE.
        std::signal(SIGPIPE, SIG_DFL);
        std::signal(SIGINT, SIG_DFL);
        std::signal(SIGTERM, SIG_DFL);
        if (o.new_pgroup) ::setpgid(0, 0);
#if defined(__linux__)
        ::prctl(PR_SET_PDEATHSIG, SIGTERM);
        if (::getppid() != parentPid) _exit(128 + SIGTERM);
#endif
        applyPosixLimits(o.limits);
        if (outPipe[0] >= 0) ::close(outPipe[0]);
        if (errPipe[0] >= 0) ::close(errPipe[0]);

        if (cwdStr && ::chdir(cwdStr) != 0) {
            writeAllStderr(chdirErr.c_str());
            _exit(126);
        }

        if (o.capture) {
            retryDup2(outPipe[1], STDOUT_FILENO);
            if (o.merge_stderr) {
                retryDup2(outPipe[1], STDERR_FILENO);
            } else {
                retryDup2(errPipe[1], STDERR_FILENO);
            }
            if (outPipe[1] > STDERR_FILENO) ::close(outPipe[1]);
            if (errPipe[1] > STDERR_FILENO) ::close(errPipe[1]);
        } else if (logStr) {
            int fd = ::open(logStr, O_WRONLY | O_CREAT | O_APPEND, 0644);
            if (fd < 0) {
                writeAllStderr(logErr.c_str());
                _exit(126);
            }
            retryDup2(fd, STDOUT_FILENO);
            retryDup2(fd, STDERR_FILENO);
            if (fd > STDERR_FILENO) ::close(fd);
        } else if (o.quiet) {
            int devnull = ::open("/dev/null", O_WRONLY);
            if (devnull >= 0) {
                retryDup2(devnull, STDOUT_FILENO);
                retryDup2(devnull, STDERR_FILENO);
                if (devnull > STDERR_FILENO) ::close(devnull);
            }
        }

        ::execve(progStr, av.data(), envp.data());
        writeAllStderr(execErr.c_str());
        _exit(127);
    }

    if (o.new_pgroup) ::setpgid(pid, pid);
    closeFd(outPipe[1]);
    closeFd(errPipe[1]);

    bool sentKill = false;
    bool sentSigkill = false;
    auto killSentAt = std::chrono::steady_clock::time_point{};
    auto checkInterrupt = [&]() {
        if (!sentKill && isInterrupted()) {
            sentKill = true;
            killSentAt = std::chrono::steady_clock::now();
            if (o.new_pgroup) ::kill(-pid, SIGTERM);
            ::kill(pid, SIGTERM);
        } else if (sentKill && !sentSigkill) {
            auto elapsedMs = std::chrono::duration_cast<std::chrono::milliseconds>(
                std::chrono::steady_clock::now() - killSentAt).count();
            if (elapsedMs >= 500) {
                sentSigkill = true;
                if (o.new_pgroup) ::kill(-pid, SIGKILL);
                ::kill(pid, SIGKILL);
            }
        }
    };

    if (o.capture) {
        setNonBlocking(outPipe[0]);
        if (errPipe[0] >= 0) setNonBlocking(errPipe[0]);
        char buffer[8192];
        while (outPipe[0] >= 0 || errPipe[0] >= 0) {
            checkInterrupt();
            struct pollfd pfds[2];
            int nfds = 0;
            int outIdx = -1, errIdx = -1;
            if (outPipe[0] >= 0) {
                outIdx = nfds;
                pfds[nfds++] = {outPipe[0], POLLIN, 0};
            }
            if (errPipe[0] >= 0) {
                errIdx = nfds;
                pfds[nfds++] = {errPipe[0], POLLIN, 0};
            }
            int pr = ::poll(pfds, static_cast<nfds_t>(nfds), 100);
            if (pr < 0) {
                if (errno == EINTR) {
                    checkInterrupt();
                    continue;
                }
                break;
            }
            if (outIdx >= 0 && (pfds[outIdx].revents & (POLLIN | POLLHUP | POLLERR))) {
                while (true) {
                    ssize_t n = ::read(outPipe[0], buffer, sizeof(buffer));
                    if (n > 0) {
                        result.out.append(buffer, static_cast<std::size_t>(n));
                    } else if (n == 0) {
                        closeFd(outPipe[0]);
                        break;
                    } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
                        break;
                    } else if (errno != EINTR) {
                        closeFd(outPipe[0]);
                        break;
                    }
                }
            }
            if (errIdx >= 0 && (pfds[errIdx].revents & (POLLIN | POLLHUP | POLLERR))) {
                while (true) {
                    ssize_t n = ::read(errPipe[0], buffer, sizeof(buffer));
                    if (n > 0) {
                        result.err.append(buffer, static_cast<std::size_t>(n));
                    } else if (n == 0) {
                        closeFd(errPipe[0]);
                        break;
                    } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
                        break;
                    } else if (errno != EINTR) {
                        closeFd(errPipe[0]);
                        break;
                    }
                }
            }
        }
    }

    int status = 0;
    pid_t w = -1;
    int killWaitMs = 0;
    int pollBackoffMs = 0;
    while (true) {
        checkInterrupt();
        w = ::waitpid(pid, &status, WNOHANG);
        if (w != 0) {
            if (w < 0 && errno == EINTR) continue;
            break;
        }
        if (sentKill) {
            killWaitMs += 20;
            if (sentSigkill || killWaitMs >= 500) {
                if (!sentSigkill) {
                    sentSigkill = true;
                    if (o.new_pgroup) ::kill(-pid, SIGKILL);
                    ::kill(pid, SIGKILL);
                }
                while ((w = ::waitpid(pid, &status, 0)) < 0 && errno == EINTR) {}
                break;
            }
            std::this_thread::sleep_for(std::chrono::milliseconds(20));
        } else {
            // Adaptive backoff (0 -> 1 -> 2 -> 5 -> 10 -> 25 -> 50ms):
            // sub-ms latency for fast tools, <0.001% CPU for long builds, and <50ms
            // Ctrl+C reaping across ALL threads in parallel_exec with zero signal race.
            if (pollBackoffMs == 0) {
                std::this_thread::yield();
                pollBackoffMs = 1;
            } else {
                std::this_thread::sleep_for(std::chrono::milliseconds(pollBackoffMs));
                if (pollBackoffMs < 2) pollBackoffMs = 2;
                else if (pollBackoffMs < 5) pollBackoffMs = 5;
                else if (pollBackoffMs < 10) pollBackoffMs = 10;
                else if (pollBackoffMs < 25) pollBackoffMs = 25;
                else pollBackoffMs = 50;
            }
        }
    }
    result.code = (w < 0) ? 124 : decodeWaitStatus(status);
    return result;
#endif
}

// ---------------------------------------------------------------- channels ---

ChannelHandle spawnChannel(const ExecOptions& o) {
    assertNotFormalNoExec("Process::spawnChannel", o.argv);
    assertExecutableRegistered("Process::spawnChannel", o);
    ChannelHandle h;
    if (o.argv.empty()) return h;

#if defined(_WIN32)
    WinChannel ch;
    if (!spawnWinProcess(o, true, ch)) return h;
    ch.id = g_nextHandleId.fetch_add(1, std::memory_order_relaxed);
    h.id = ch.id;
    h.pid = static_cast<int64_t>(ch.pid);
    h.has_stdin = (ch.stdinWriter != nullptr);
    h.has_stdout = (ch.hStdoutR != nullptr);
    h.has_stderr = (ch.hStderrR != nullptr);
    h.has_ctrl = (ch.hCtrlOutR != nullptr || ch.ctrlInWriter != nullptr);
    std::lock_guard<std::mutex> lock(g_chanMutex);
    g_channels[ch.id] = std::move(ch);
    return h;
#else
    int inPipe[2] = {-1, -1};
    int outPipe[2] = {-1, -1};
    int errPipe[2] = {-1, -1};
    int ctrlInPipe[2] = {-1, -1};   // parent writes [1] -> child reads [0]
    int ctrlOutPipe[2] = {-1, -1};  // child writes [1] -> parent reads [0]

    auto closePipes = [&]() {
        closeFd(inPipe[0]); closeFd(inPipe[1]);
        closeFd(outPipe[0]); closeFd(outPipe[1]);
        closeFd(errPipe[0]); closeFd(errPipe[1]);
        closeFd(ctrlInPipe[0]); closeFd(ctrlInPipe[1]);
        closeFd(ctrlOutPipe[0]); closeFd(ctrlOutPipe[1]);
    };

    if (o.pipe_stdin && !createCloexecPipe(inPipe)) return h;
    if (o.pipe_stdout && !createCloexecPipe(outPipe)) { closePipes(); return h; }
    if (o.pipe_stderr && !createCloexecPipe(errPipe)) { closePipes(); return h; }
    if (o.pipe_ctrl) {
        if (!createCloexecPipe(ctrlInPipe) || !createCloexecPipe(ctrlOutPipe)) {
            closePipes();
            return h;
        }
    }

    std::map<std::string, std::string> envMap = o.env;
    if (o.pipe_ctrl) {
        envMap["GCPKG_CTRL_READ_FD"] = std::to_string(ctrlInPipe[0]);
        envMap["GCPKG_CTRL_WRITE_FD"] = std::to_string(ctrlOutPipe[1]);
    }

    std::string pathEnv;
    std::vector<std::string> envStrings = buildMergedEnv(envMap, o.clean_env, pathEnv);
    std::vector<char*> envp;
    envp.reserve(envStrings.size() + 1);
    for (auto& s : envStrings) envp.push_back(const_cast<char*>(s.c_str()));
    envp.push_back(nullptr);

    std::string resolvedProg = resolveProgram(o.argv[0], pathEnv, o.cwd, o.clean_env);
    if (resolvedProg.empty()) { closePipes(); return h; }
    std::vector<char*> av;
    av.reserve(o.argv.size() + 1);
    for (const auto& arg : o.argv) av.push_back(const_cast<char*>(arg.c_str()));
    av.push_back(nullptr);

    const char* cwdStr = o.cwd.empty() ? nullptr : o.cwd.c_str();
    const char* logStr = o.log.empty() ? nullptr : o.log.c_str();
    const char* progStr = resolvedProg.c_str();

    std::string chdirErr = "gcpkg: chdir failed: " + o.cwd + "\n";
    std::string logErr = "gcpkg: cannot open log file: " + o.log + "\n";
    std::string execErr = "gcpkg: cannot execute '" + o.argv[0] + "'\n";

    pid_t parentPid = ::getpid();
    pid_t pid = ::fork();
    if (pid < 0) {
        closePipes();
        return h;
    }
    if (pid == 0) {
        // Restore default signal dispositions so children never inherit SIG_IGN for SIGPIPE.
        std::signal(SIGPIPE, SIG_DFL);
        std::signal(SIGINT, SIG_DFL);
        std::signal(SIGTERM, SIG_DFL);
        // Put child in its own process group so stopProcess reaps the whole tree.
        if (o.new_pgroup) ::setpgid(0, 0);
#if defined(__linux__)
        ::prctl(PR_SET_PDEATHSIG, SIGTERM);
        if (::getppid() != parentPid) _exit(128 + SIGTERM);
#endif
        applyPosixLimits(o.limits);
        if (inPipe[1] >= 0) ::close(inPipe[1]);
        if (outPipe[0] >= 0) ::close(outPipe[0]);
        if (errPipe[0] >= 0) ::close(errPipe[0]);
        if (ctrlInPipe[1] >= 0) ::close(ctrlInPipe[1]);
        if (ctrlOutPipe[0] >= 0) ::close(ctrlOutPipe[0]);
        // Clear FD_CLOEXEC on child control FDs so they survive execve.
        if (ctrlInPipe[0] >= 0) ::fcntl(ctrlInPipe[0], F_SETFD, 0);
        if (ctrlOutPipe[1] >= 0) ::fcntl(ctrlOutPipe[1], F_SETFD, 0);

        if (cwdStr && ::chdir(cwdStr) != 0) {
            writeAllStderr(chdirErr.c_str());
            _exit(126);
        }

        if (inPipe[0] >= 0) {
            retryDup2(inPipe[0], STDIN_FILENO);
            if (inPipe[0] > STDERR_FILENO) ::close(inPipe[0]);
        }

        if (outPipe[1] >= 0 || errPipe[1] >= 0) {
            if (outPipe[1] >= 0) {
                retryDup2(outPipe[1], STDOUT_FILENO);
                if (outPipe[1] > STDERR_FILENO) ::close(outPipe[1]);
            }
            if (errPipe[1] >= 0) {
                retryDup2(errPipe[1], STDERR_FILENO);
                if (errPipe[1] > STDERR_FILENO) ::close(errPipe[1]);
            } else if (logStr) {
                int fd = ::open(logStr, O_WRONLY | O_CREAT | O_APPEND, 0644);
                if (fd >= 0) {
                    retryDup2(fd, STDERR_FILENO);
                    if (fd > STDERR_FILENO) ::close(fd);
                }
            } else if (o.quiet) {
                int devnull = ::open("/dev/null", O_WRONLY);
                if (devnull >= 0) {
                    retryDup2(devnull, STDERR_FILENO);
                    if (devnull > STDERR_FILENO) ::close(devnull);
                }
            }
        } else if (logStr) {
            int fd = ::open(logStr, O_WRONLY | O_CREAT | O_APPEND, 0644);
            if (fd < 0) {
                writeAllStderr(logErr.c_str());
                _exit(126);
            }
            retryDup2(fd, STDOUT_FILENO);
            retryDup2(fd, STDERR_FILENO);
            if (fd > STDERR_FILENO) ::close(fd);
        } else if (o.quiet) {
            int devnull = ::open("/dev/null", O_WRONLY);
            if (devnull >= 0) {
                retryDup2(devnull, STDOUT_FILENO);
                retryDup2(devnull, STDERR_FILENO);
                if (devnull > STDERR_FILENO) ::close(devnull);
            }
        }

        ::execve(progStr, av.data(), envp.data());
        writeAllStderr(execErr.c_str());
        _exit(127);
    }

    // Best-effort setpgid on parent side too to close the race window.
    if (o.new_pgroup) ::setpgid(pid, pid);

    closeFd(inPipe[0]);
    closeFd(outPipe[1]);
    closeFd(errPipe[1]);
    closeFd(ctrlInPipe[0]);
    closeFd(ctrlOutPipe[1]);

    setNonBlocking(inPipe[1]);
    setNonBlocking(outPipe[0]);
    setNonBlocking(errPipe[0]);
    setNonBlocking(ctrlInPipe[1]);
    setNonBlocking(ctrlOutPipe[0]);

    PosixChannel ch;
    ch.id = g_nextHandleId.fetch_add(1, std::memory_order_relaxed);
    ch.pid = pid;
    ch.pgid = o.new_pgroup ? pid : 0;
    ch.stdinFd = inPipe[1];
    ch.stdoutFd = outPipe[0];
    ch.stderrFd = errPipe[0];
    ch.ctrlOutFd = ctrlOutPipe[0];
    ch.ctrlInFd = ctrlInPipe[1];

    h.id = ch.id;
    h.pid = static_cast<int64_t>(pid);
    h.has_stdin = (ch.stdinFd >= 0);
    h.has_stdout = (ch.stdoutFd >= 0);
    h.has_stderr = (ch.stderrFd >= 0);
    h.has_ctrl = (ch.ctrlOutFd >= 0 || ch.ctrlInFd >= 0);

    std::lock_guard<std::mutex> lock(g_chanMutex);
    g_channels[ch.id] = ch;
    return h;
#endif
}

int64_t spawnBackground(const ExecOptions& o) {
    assertNotFormalNoExec("Process::spawnBackground", o.argv);
    assertExecutableRegistered("Process::spawnBackground", o);
    ChannelHandle h = spawnChannel(o);
    return h.id;
}

int readChannel(int64_t handleId, int stream, std::string& outBuf, std::size_t maxBytes) {
    outBuf.clear();
    if (maxBytes == 0) maxBytes = 65536;
#if defined(_WIN32)
    HANDLE pipe = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleId);
        if (it == g_channels.end()) return -1;
        if (stream == 3) pipe = it->second.hCtrlOutR;
        else if (stream == 2) pipe = it->second.hStderrR;
        else pipe = it->second.hStdoutR;
    }
    if (!pipe) return -1;
    DWORD avail = 0;
    if (!PeekNamedPipe(pipe, nullptr, 0, nullptr, &avail, nullptr)) {
        closeChannelStream(handleId, stream);
        return -1;
    }
    if (avail == 0) return 0;
    DWORD toRead = static_cast<DWORD>(std::min<std::size_t>(avail, maxBytes));
    outBuf.resize(toRead);
    DWORD got = 0;
    if (!ReadFile(pipe, outBuf.data(), toRead, &got, nullptr) || got == 0) {
        outBuf.clear();
        closeChannelStream(handleId, stream);
        return -1;
    }
    outBuf.resize(got);
    return static_cast<int>(got);
#else
    int fd = -1;
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleId);
        if (it == g_channels.end()) return -1;
        if (stream == 3) fd = it->second.ctrlOutFd;
        else if (stream == 2) fd = it->second.stderrFd;
        else fd = it->second.stdoutFd;
    }
    if (fd < 0) return -1;
    outBuf.resize(maxBytes);
    ssize_t n = ::read(fd, outBuf.data(), maxBytes);
    if (n > 0) {
        outBuf.resize(static_cast<std::size_t>(n));
        return static_cast<int>(n);
    }
    outBuf.clear();
    if (n == 0) {
        closeChannelStream(handleId, stream);
        return -1;
    }
    if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) {
        return 0;
    }
    closeChannelStream(handleId, stream);
    return -1;
#endif
}

bool writeChannel(int64_t handleId, const char* data, std::size_t len, std::size_t& written, int stream) {
    written = 0;
    if (!data || len == 0) return true;
#if defined(_WIN32)
    std::shared_ptr<WinAsyncWriter> writer;
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleId);
        if (it == g_channels.end()) return false;
        writer = (stream == 4) ? it->second.ctrlInWriter : it->second.stdinWriter;
    }
    if (!writer) return false;
    return writer->enqueue(data, len, written);
#else
    int fd = -1;
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleId);
        if (it == g_channels.end()) return false;
        fd = (stream == 4) ? it->second.ctrlInFd : it->second.stdinFd;
    }
    if (fd < 0) return false;
    ssize_t n = ::write(fd, data, len);
    if (n >= 0) {
        written = static_cast<std::size_t>(n);
        return true;
    }
    if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) {
        written = 0;
        return true;
    }
    return false;
#endif
}

void closeChannelStream(int64_t handleId, int stream) {
    std::lock_guard<std::mutex> lock(g_chanMutex);
    auto it = g_channels.find(handleId);
    if (it == g_channels.end()) return;
#if defined(_WIN32)
    if (stream == 0 && it->second.stdinWriter) { it->second.stdinWriter->requestClose(); it->second.stdinWriter.reset(); }
    if (stream == 1 && it->second.hStdoutR) { CloseHandle(it->second.hStdoutR); it->second.hStdoutR = nullptr; }
    if (stream == 2 && it->second.hStderrR) { CloseHandle(it->second.hStderrR); it->second.hStderrR = nullptr; }
    if (stream == 3 && it->second.hCtrlOutR) { CloseHandle(it->second.hCtrlOutR); it->second.hCtrlOutR = nullptr; }
    if (stream == 4 && it->second.ctrlInWriter) { it->second.ctrlInWriter->requestClose(); it->second.ctrlInWriter.reset(); }
#else
    if (stream == 0) closeFd(it->second.stdinFd);
    if (stream == 1) closeFd(it->second.stdoutFd);
    if (stream == 2) closeFd(it->second.stderrFd);
    if (stream == 3) closeFd(it->second.ctrlOutFd);
    if (stream == 4) closeFd(it->second.ctrlInFd);
#endif
}

bool hasCtrlChannel() {
#if defined(_WIN32)
    const char* r = std::getenv("GCPKG_CTRL_READ_HANDLE");
    const char* w = std::getenv("GCPKG_CTRL_WRITE_HANDLE");
    return (r && *r) || (w && *w);
#else
    const char* r = std::getenv("GCPKG_CTRL_READ_FD");
    const char* w = std::getenv("GCPKG_CTRL_WRITE_FD");
    return (r && *r) || (w && *w);
#endif
}

int readCtrl(std::string& outBuf, std::size_t maxBytes) {
    outBuf.clear();
    if (maxBytes == 0) maxBytes = 65536;
#if defined(_WIN32)
    const char* r = std::getenv("GCPKG_CTRL_READ_HANDLE");
    if (!r || !*r) return -1;
    HANDLE h = reinterpret_cast<HANDLE>(static_cast<uintptr_t>(std::strtoull(r, nullptr, 10)));
    if (!h || h == INVALID_HANDLE_VALUE) return -1;
    DWORD avail = 0;
    if (!PeekNamedPipe(h, nullptr, 0, nullptr, &avail, nullptr)) return -1;
    if (avail == 0) return 0;
    DWORD toRead = static_cast<DWORD>(std::min<std::size_t>(avail, maxBytes));
    outBuf.resize(toRead);
    DWORD got = 0;
    if (!ReadFile(h, outBuf.data(), toRead, &got, nullptr) || got == 0) {
        outBuf.clear();
        return -1;
    }
    outBuf.resize(got);
    return static_cast<int>(got);
#else
    const char* r = std::getenv("GCPKG_CTRL_READ_FD");
    if (!r || !*r) return -1;
    int fd = std::atoi(r);
    if (fd < 0) return -1;
    struct pollfd pfd { fd, POLLIN, 0 };
    int pr = ::poll(&pfd, 1, 0);
    if (pr < 0) return (errno == EINTR) ? 0 : -1;
    if (pr == 0) return 0;
    if (pfd.revents & POLLNVAL) return -1;
    if (pfd.revents & (POLLIN | POLLHUP | POLLERR)) {
        outBuf.resize(maxBytes);
        ssize_t n = ::read(fd, outBuf.data(), maxBytes);
        if (n > 0) {
            outBuf.resize(static_cast<std::size_t>(n));
            return static_cast<int>(n);
        }
        outBuf.clear();
        if (n == 0) return -1;
        if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) return 0;
        return -1;
    }
    return 0;
#endif
}

bool writeCtrl(const char* data, std::size_t len) {
    if (!data || len == 0) return true;
#if defined(_WIN32)
    const char* w = std::getenv("GCPKG_CTRL_WRITE_HANDLE");
    if (!w || !*w) return false;
    HANDLE h = reinterpret_cast<HANDLE>(static_cast<uintptr_t>(std::strtoull(w, nullptr, 10)));
    if (!h || h == INVALID_HANDLE_VALUE) return false;
    std::size_t off = 0;
    while (off < len) {
        DWORD written = 0;
        DWORD toWrite = static_cast<DWORD>(std::min<std::size_t>(len - off, 65536));
        if (!WriteFile(h, data + off, toWrite, &written, nullptr) || written == 0) return false;
        off += written;
    }
    return true;
#else
    const char* w = std::getenv("GCPKG_CTRL_WRITE_FD");
    if (!w || !*w) return false;
    int fd = std::atoi(w);
    if (fd < 0) return false;
    std::size_t off = 0;
    while (off < len) {
        ssize_t n = ::write(fd, data + off, len - off);
        if (n > 0) {
            off += static_cast<std::size_t>(n);
        } else if (n < 0 && errno == EINTR) {
            continue;
        } else {
            return false;
        }
    }
    return true;
#endif
}

bool pollCtrl(int timeoutMs) {
    if (timeoutMs < 0) timeoutMs = 0;
#if defined(_WIN32)
    const char* r = std::getenv("GCPKG_CTRL_READ_HANDLE");
    if (!r || !*r) return false;
    HANDLE h = reinterpret_cast<HANDLE>(static_cast<uintptr_t>(std::strtoull(r, nullptr, 10)));
    if (!h || h == INVALID_HANDLE_VALUE) return false;
    int elapsed = 0;
    while (true) {
        DWORD avail = 0;
        if (!PeekNamedPipe(h, nullptr, 0, nullptr, &avail, nullptr) || avail > 0) return true;
        if (elapsed >= timeoutMs) return false;
        int nap = std::min(10, timeoutMs - elapsed);
        std::this_thread::sleep_for(std::chrono::milliseconds(nap));
        elapsed += nap;
    }
#else
    const char* r = std::getenv("GCPKG_CTRL_READ_FD");
    if (!r || !*r) return false;
    int fd = std::atoi(r);
    if (fd < 0) return false;
    struct pollfd pfd { fd, POLLIN, 0 };
    int pr = ::poll(&pfd, 1, timeoutMs);
    return pr > 0 && (pfd.revents & (POLLIN | POLLHUP | POLLERR));
#endif
}

bool stdinIsTty() {
#if defined(_WIN32)
    HANDLE hIn = GetStdHandle(STD_INPUT_HANDLE);
    if (!hIn || hIn == INVALID_HANDLE_VALUE) return false;
    DWORD mode = 0;
    return GetConsoleMode(hIn, &mode) != 0;
#else
    return ::isatty(STDIN_FILENO) != 0;
#endif
}

int readStdin(std::string& outBuf, std::size_t maxBytes) {
    outBuf.clear();
    if (maxBytes == 0) maxBytes = 65536;
#if defined(_WIN32)
    ensureWinStdinStarted();
    auto& st = winStdin();
    std::lock_guard<std::mutex> lock(st.mu);
    if (!st.buf.empty()) {
        std::size_t n = std::min(st.buf.size(), maxBytes);
        outBuf.assign(st.buf.data(), n);
        st.buf.erase(0, n);
        return static_cast<int>(n);
    }
    return st.eof ? -1 : 0;
#else
    // POSIX: poll(STDIN_FILENO, POLLIN, 0) + single read() without EVER mutating
    // O_NONBLOCK on the shared terminal file description (prevents breaking parent shell!).
    struct pollfd pfd { STDIN_FILENO, POLLIN, 0 };
    int pr = ::poll(&pfd, 1, 0);
    if (pr < 0) {
        if (errno == EINTR) return 0;
        return -1;
    }
    if (pr == 0) return 0;
    if (pfd.revents & POLLNVAL) return -1;
    if (pfd.revents & (POLLIN | POLLHUP | POLLERR)) {
        outBuf.resize(maxBytes);
        ssize_t n = ::read(STDIN_FILENO, outBuf.data(), maxBytes);
        if (n > 0) {
            outBuf.resize(static_cast<std::size_t>(n));
            return static_cast<int>(n);
        }
        outBuf.clear();
        if (n == 0) return -1;
        if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) return 0;
        return -1;
    }
    return 0;
#endif
}

std::vector<int64_t> pollChannels(const std::vector<int64_t>& handleIds, int timeoutMs,
                                  bool includeStdin, bool* outStdinReady) {
    std::vector<int64_t> ready;
    if (outStdinReady) *outStdinReady = false;
    if (handleIds.empty() && !includeStdin) return ready;
    if (timeoutMs < 0) timeoutMs = 0;
#if defined(_WIN32)
    if (includeStdin) ensureWinStdinStarted();
    int elapsed = 0;
    const int step = 10;
    bool stdinHit = false;
    while (true) {
        {
            std::lock_guard<std::mutex> lock(g_chanMutex);
            for (int64_t id : handleIds) {
                auto it = g_channels.find(id);
                if (it == g_channels.end()) continue;
                DWORD avail = 0;
                bool hasData = false;
                if (it->second.hStdoutR) {
                    if (!PeekNamedPipe(it->second.hStdoutR, nullptr, 0, nullptr, &avail, nullptr) || avail > 0) {
                        hasData = true;  // readable OR broken pipe (EOF)
                    }
                }
                if (!hasData && it->second.hStderrR) {
                    if (!PeekNamedPipe(it->second.hStderrR, nullptr, 0, nullptr, &avail, nullptr) || avail > 0) {
                        hasData = true;  // readable OR broken pipe (EOF)
                    }
                }
                if (!hasData && it->second.hCtrlOutR) {
                    if (!PeekNamedPipe(it->second.hCtrlOutR, nullptr, 0, nullptr, &avail, nullptr) || avail > 0) {
                        hasData = true;
                    }
                }
                if (hasData) ready.push_back(id);
            }
        }
        if (includeStdin) {
            auto& st = winStdin();
            std::lock_guard<std::mutex> lk(st.mu);
            if (!st.buf.empty() || st.eof) stdinHit = true;
        }
        if (!ready.empty() || stdinHit || elapsed >= timeoutMs) break;
        int nap = std::min(step, timeoutMs - elapsed);
        if (nap > 0) std::this_thread::sleep_for(std::chrono::milliseconds(nap));
        elapsed += nap;
    }
    if (outStdinReady) *outStdinReady = stdinHit;
    return ready;
#else
    std::vector<struct pollfd> pfds;
    std::vector<int64_t> owners;
    int stdinIdx = -1;
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        for (int64_t id : handleIds) {
            auto it = g_channels.find(id);
            if (it == g_channels.end()) continue;
            if (it->second.stdoutFd >= 0) {
                pfds.push_back({it->second.stdoutFd, POLLIN, 0});
                owners.push_back(id);
            }
            if (it->second.stderrFd >= 0) {
                pfds.push_back({it->second.stderrFd, POLLIN, 0});
                owners.push_back(id);
            }
            if (it->second.ctrlOutFd >= 0) {
                pfds.push_back({it->second.ctrlOutFd, POLLIN, 0});
                owners.push_back(id);
            }
        }
    }
    if (includeStdin) {
        stdinIdx = static_cast<int>(pfds.size());
        pfds.push_back({STDIN_FILENO, POLLIN, 0});
        owners.push_back(-1);
    }
    if (pfds.empty()) return ready;
    int pr = ::poll(pfds.data(), static_cast<nfds_t>(pfds.size()), timeoutMs);
    if (pr <= 0) return ready;
    for (std::size_t i = 0; i < pfds.size(); ++i) {
        if (static_cast<int>(i) == stdinIdx) {
            if (pfds[i].revents & (POLLIN | POLLHUP | POLLERR | POLLNVAL)) {
                if (outStdinReady) *outStdinReady = true;
            }
        } else if (pfds[i].revents & (POLLIN | POLLHUP | POLLERR)) {
            int64_t id = owners[i];
            if (std::find(ready.begin(), ready.end(), id) == ready.end()) {
                ready.push_back(id);
            }
        }
    }
    return ready;
#endif
}

bool isPidAlive(int64_t pid) {
    if (pid <= 0) return false;
#if defined(_WIN32)
    HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, static_cast<DWORD>(pid));
    if (!h) return GetLastError() == ERROR_ACCESS_DENIED;
    DWORD code = 0;
    BOOL ok = GetExitCodeProcess(h, &code);
    CloseHandle(h);
    return ok && code == STILL_ACTIVE;
#else
    if (::kill(static_cast<pid_t>(pid), 0) == 0) return true;
    return errno == EPERM;
#endif
}

int64_t getPidStartTime(int64_t pid) {
    if (pid <= 0) return 0;
#if defined(_WIN32)
    HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, static_cast<DWORD>(pid));
    if (!h) return 0;
    FILETIME createT{}, exitT{}, kernT{}, userT{};
    int64_t out = 0;
    if (GetProcessTimes(h, &createT, &exitT, &kernT, &userT)) {
        ULARGE_INTEGER ui{};
        ui.LowPart = createT.dwLowDateTime;
        ui.HighPart = createT.dwHighDateTime;
        out = static_cast<int64_t>(ui.QuadPart);
    }
    CloseHandle(h);
    return out;
#elif defined(__linux__) || defined(__ANDROID__)
    std::ifstream f("/proc/" + std::to_string(pid) + "/stat");
    if (!f) return 0;
    std::string line;
    std::getline(f, line);
    auto rparen = line.rfind(')');
    if (rparen == std::string::npos || rparen + 2 >= line.size()) return 0;
    // Fields after ") ": 3=state, ..., 22=starttime (index 19 after rparen)
    std::size_t pos = rparen + 2;
    int field = 3;
    while (pos < line.size()) {
        auto sp = line.find(' ', pos);
        if (field == 22) {
            std::string tok = (sp == std::string::npos) ? line.substr(pos) : line.substr(pos, sp - pos);
            return std::strtoll(tok.c_str(), nullptr, 10);
        }
        if (sp == std::string::npos) break;
        pos = sp + 1;
        ++field;
    }
    return 0;
#else
    return 0;
#endif
}

bool pollProcess(int64_t handleOrPid, bool& running, int& exitCode) {
    running = false;
    exitCode = 0;
    if (handleOrPid <= 0) return false;
#if defined(_WIN32)
    std::lock_guard<std::mutex> lock(g_chanMutex);
    auto it = g_channels.find(handleOrPid);
    if (it == g_channels.end()) return false;
    if (it->second.exited) {
        exitCode = it->second.exitCode;
        return true;
    }
    DWORD wr = WaitForSingleObject(it->second.hProc, 0);
    if (wr == WAIT_TIMEOUT) {
        running = true;
        return true;
    }
    DWORD ec = 124;
    GetExitCodeProcess(it->second.hProc, &ec);
    it->second.exited = true;
    it->second.exitCode = static_cast<int>(ec);
    exitCode = it->second.exitCode;
    return true;
#else
    pid_t pid = -1;
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleOrPid);
        if (it != g_channels.end()) {
            if (it->second.exited) {
                exitCode = it->second.exitCode;
                return true;
            }
            pid = it->second.pid;
        } else {
            pid = static_cast<pid_t>(handleOrPid);
        }
    }
    int status = 0;
    pid_t w = ::waitpid(pid, &status, WNOHANG);
    if (w == 0) {
        running = true;
        return true;
    }
    if (w < 0) {
        exitCode = -1;
        return false;
    }
    exitCode = decodeWaitStatus(status);
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleOrPid);
        if (it != g_channels.end()) {
            it->second.exited = true;
            it->second.exitCode = exitCode;
        }
    }
    return true;
#endif
}

int stopProcess(int64_t handleOrPid, int timeoutMs) {
    if (handleOrPid <= 0) return 0;
    bool running = false;
    int code = 0;
    bool known = pollProcess(handleOrPid, running, code);
    if (!known || !running) {
#if !defined(_WIN32)
        pid_t orphanPgid = -1;
        {
            std::lock_guard<std::mutex> lock(g_chanMutex);
            auto it = g_channels.find(handleOrPid);
            if (it != g_channels.end()) {
                orphanPgid = it->second.pgid;
            }
        }
        // Reap any surviving orphaned grandchildren in the child's process group!
        if (orphanPgid > 0 && ::kill(-orphanPgid, 0) == 0) {
            ::kill(-orphanPgid, SIGTERM);
            for (int w = 0; w < 10 && ::kill(-orphanPgid, 0) == 0; ++w) {
                std::this_thread::sleep_for(std::chrono::milliseconds(10));
            }
            if (::kill(-orphanPgid, 0) == 0) {
                ::kill(-orphanPgid, SIGKILL);
            }
        }
#endif
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleOrPid);
        if (it != g_channels.end()) {
#if defined(_WIN32)
            closeWinChannelHandles(it->second);
#else
            closeFd(it->second.stdinFd);
            closeFd(it->second.stdoutFd);
            closeFd(it->second.stderrFd);
            closeFd(it->second.ctrlOutFd);
            closeFd(it->second.ctrlInFd);
#endif
            g_channels.erase(it);
        }
        return code;
    }

#if defined(_WIN32)
    HANDLE hJob = nullptr;
    HANDLE hProc = nullptr;
    DWORD pid = 0;
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleOrPid);
        if (it == g_channels.end()) return 0;
        hJob = it->second.hJob;
        hProc = it->second.hProc;
        pid = it->second.pid;
    }
    GenerateConsoleCtrlEvent(CTRL_BREAK_EVENT, pid);
    if (WaitForSingleObject(hProc, static_cast<DWORD>(timeoutMs > 0 ? timeoutMs : 100)) == WAIT_TIMEOUT) {
        if (hJob) TerminateJobObject(hJob, 137);
        else TerminateProcess(hProc, 137);
        WaitForSingleObject(hProc, 2000);
    }
    DWORD ec = 137;
    GetExitCodeProcess(hProc, &ec);
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleOrPid);
        if (it != g_channels.end()) {
            closeWinChannelHandles(it->second);
            g_channels.erase(it);
        }
    }
    return static_cast<int>(ec);
#else
    pid_t pid = -1;
    pid_t pgid = -1;
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleOrPid);
        if (it != g_channels.end()) {
            pid = it->second.pid;
            pgid = it->second.pgid;
        } else {
            pid = static_cast<pid_t>(handleOrPid);
            pgid = pid;
        }
    }
    // Signal the entire process group first so descendant processes are cleanly reaped.
    if (pgid > 0) ::kill(-pgid, SIGTERM);
    ::kill(pid, SIGTERM);

    int waited = 0;
    const int step = 20;
    while (waited < timeoutMs) {
        std::this_thread::sleep_for(std::chrono::milliseconds(step));
        waited += step;
        if (pollProcess(handleOrPid, running, code) && !running) {
            break;
        }
    }
    if (running) {
        if (pgid > 0) ::kill(-pgid, SIGKILL);
        ::kill(pid, SIGKILL);
        int status = 0;
        pid_t w = -1;
        while ((w = ::waitpid(pid, &status, 0)) < 0 && errno == EINTR) {}
        code = (w < 0) ? 124 : decodeWaitStatus(status);
    }
    {
        std::lock_guard<std::mutex> lock(g_chanMutex);
        auto it = g_channels.find(handleOrPid);
        if (it != g_channels.end()) {
            closeFd(it->second.stdinFd);
            closeFd(it->second.stdoutFd);
            closeFd(it->second.stderrFd);
            closeFd(it->second.ctrlOutFd);
            closeFd(it->second.ctrlInFd);
            g_channels.erase(it);
        }
    }
    return code;
#endif
}

// ---------------------------------------------------------------- file locks -

int64_t lockFile(const std::string& path, bool exclusive, bool blocking) {
    assertFsGateAllowed("fs.lock_file", path, true, false);
    std::error_code ec;
#if defined(_WIN32)
    std::wstring w = toWide(path);
    fs::path p(w);
    if (p.has_parent_path()) {
        fs::create_directories(p.parent_path(), ec);
    }
    HANDLE h = CreateFileW(w.c_str(), GENERIC_READ | GENERIC_WRITE,
                           FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
                           OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return -1;
    OVERLAPPED ov{};
    DWORD flags = (exclusive ? LOCKFILE_EXCLUSIVE_LOCK : 0) |
                  (blocking ? 0 : LOCKFILE_FAIL_IMMEDIATELY);
    if (!LockFileEx(h, flags, 0, MAXDWORD, MAXDWORD, &ov)) {
        CloseHandle(h);
        return -1;
    }
    int64_t id = g_nextLockId.fetch_add(1, std::memory_order_relaxed);
    std::lock_guard<std::mutex> lock(g_lockMutex);
    g_locks[id] = h;
    return id;
#else
    fs::path p(path);
    if (p.has_parent_path()) {
        fs::create_directories(p.parent_path(), ec);
    }
    // Canonical POSIX flock inode-verification loop:
    //   1. Honor `isInterrupted()` on EINTR so SIGINT/SIGTERM never hangs on blocking flock.
    //   2. Verify the locked fd's (st_dev, st_ino) still matches the path on disk so an
    //      external unlink/recreate cannot cause two processes to lock distinct inodes.
    const int op = (exclusive ? LOCK_EX : LOCK_SH) | (blocking ? 0 : LOCK_NB);
    int fd = -1;
    for (int attempt = 0; attempt < 64; ++attempt) {
        if (blocking && isInterrupted()) return -1;
        fd = ::open(path.c_str(), O_RDWR | O_CREAT | O_CLOEXEC, 0644);
        if (fd < 0) return -1;
        bool locked = false;
        while (::flock(fd, op) != 0) {
            if (errno == EINTR && blocking) {
                if (isInterrupted()) {
                    ::close(fd);
                    return -1;
                }
                continue;
            }
            ::close(fd);
            return -1;
        }
        locked = true;
        struct stat stFd {}, stPath {};
        if (locked && ::fstat(fd, &stFd) == 0 && ::stat(path.c_str(), &stPath) == 0 &&
            stFd.st_dev == stPath.st_dev && stFd.st_ino == stPath.st_ino) {
            int64_t id = g_nextLockId.fetch_add(1, std::memory_order_relaxed);
            std::lock_guard<std::mutex> lock(g_lockMutex);
            g_locks[id] = fd;
            return id;
        }
        ::flock(fd, LOCK_UN);
        ::close(fd);
        fd = -1;
        if (!blocking) return -1;
    }
    return -1;
#endif
}

void unlockFile(int64_t lockId) {
    if (lockId <= 0) return;
#if defined(_WIN32)
    HANDLE h = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_lockMutex);
        auto it = g_locks.find(lockId);
        if (it == g_locks.end()) return;
        h = it->second;
        g_locks.erase(it);
    }
    OVERLAPPED ov{};
    UnlockFileEx(h, 0, MAXDWORD, MAXDWORD, &ov);
    CloseHandle(h);
#else
    int fd = -1;
    {
        std::lock_guard<std::mutex> lock(g_lockMutex);
        auto it = g_locks.find(lockId);
        if (it == g_locks.end()) return;
        fd = it->second;
        g_locks.erase(it);
    }
    ::flock(fd, LOCK_UN);
    ::close(fd);
#endif
}

bool isInterrupted() {
    return g_interruptedFlag.load(std::memory_order_acquire);
}

void setInterrupted(bool v) {
    g_interruptedFlag.store(v, std::memory_order_release);
}

void lockFormalNoExecMode() {
    std::lock_guard<std::mutex> lk(g_formalGuardMutex);
    if (!g_formalNoExecMode.exchange(true, std::memory_order_acq_rel)) {
        installKernelNoSpawnGuard();
    }
}

bool isFormalNoExecMode() {
    return g_formalNoExecMode.load(std::memory_order_acquire);
}

std::string formalKernelGuardStatus() {
    std::lock_guard<std::mutex> lk(g_formalGuardMutex);
#if defined(_WIN32)
    if (g_formalJobHandle != nullptr && g_formalKernelGuard.empty()) {
        return "win32-job-object(ActiveProcessLimit=1)";
    }
#endif
    return g_formalKernelGuard;
}

bool registerAllowedExecutable(const std::string& fullPath,
                               const std::string& source,
                               const std::string& owner,
                               std::string& outErr) {
    if (fullPath.empty()) {
        outErr = "E_EXEC_ALLOWLIST_REQUIRES_FULL_PATH: empty executable path";
        return false;
    }
    if (fullPath.find('*') != std::string::npos || fullPath.find('?') != std::string::npos) {
        outErr = "E_EXEC_ALLOWLIST_WILDCARD_FORBIDDEN: wildcard executable registration is strictly forbidden ('" + fullPath + "')";
        return false;
    }
    char lastCh = fullPath.back();
    if (lastCh == '/' || lastCh == '\\') {
        outErr = "E_EXEC_ALLOWLIST_DIR_FORBIDDEN: registering a directory is strictly forbidden; register individual executable files only ('" + fullPath + "')";
        return false;
    }
    fs::path p(fullPath);
    if (!p.is_absolute()) {
        outErr = "E_EXEC_ALLOWLIST_REQUIRES_FULL_PATH: must register absolute full path, not bare command name ('" + fullPath + "')";
        return false;
    }
    std::error_code ec;
    if (fs::is_directory(p, ec) && !ec) {
        outErr = "E_EXEC_ALLOWLIST_DIR_FORBIDDEN: registering a directory is strictly forbidden; register individual executable files only ('" + fullPath + "')";
        return false;
    }
    std::string exact = normalizeExecPathKey(fullPath);
    std::string canon = canonicalizeExecPath(exact);
    if (isForbiddenHostPath(exact) || isForbiddenHostPath(canon)) {
        outErr = "E_FORBIDDEN_HOST_DIR: refusing to register executable in permanently banned host directory ('" + fullPath + "')";
        return false;
    }
    RegisteredExecutable rec{exact, canon, source.empty() ? "unknown" : source, owner.empty() ? "unknown" : owner};
    {
        std::lock_guard<std::mutex> lk(g_allowlistMutex);
        g_allowedByExact[exact] = rec;
        if (!canon.empty()) {
            g_allowedByCanon[canon] = rec;
        }
        if (source == "self") {
            g_selfExeRegistered = exact;
        }
    }
    // Permit exact single-file stat/read on the registered executable (NEVER its parent directory!).
    {
        std::unique_lock<std::shared_mutex> flk(g_fsGateMutex);
        pushUniqueStr(g_fsGateExactReadFiles, normalizeFsPathKey(exact));
        if (!canon.empty()) pushUniqueStr(g_fsGateExactReadFiles, normalizeFsPathKey(canon));
    }
    return true;
}

void clearAllowedExecutables(const std::string& selfExePath) {
    std::lock_guard<std::mutex> lk(g_allowlistMutex);
    std::string keepSelf = selfExePath.empty() ? g_selfExeRegistered : normalizeExecPathKey(selfExePath);
    g_allowedByExact.clear();
    g_allowedByCanon.clear();
    if (!keepSelf.empty()) {
        std::string canon = canonicalizeExecPath(keepSelf);
        RegisteredExecutable rec{keepSelf, canon, "self", "gcpkg-self"};
        g_allowedByExact[keepSelf] = rec;
        if (!canon.empty()) g_allowedByCanon[canon] = rec;
        g_selfExeRegistered = keepSelf;
    }
}

void setExecAllowlistEnforced(bool enabled) {
    if (!enabled) {
        std::fprintf(stderr,
            "FATAL [E_SECURITY_POLICY_VIOLATION]: disabling the C++20 full-path executable allowlist is strictly forbidden!\n");
        std::fflush(stderr);
        std::abort();
    }
    g_execAllowlistEnforced.store(true, std::memory_order_release);
}

bool isExecAllowlistEnforced() {
    return g_execAllowlistEnforced.load(std::memory_order_acquire);
}

std::vector<RegisteredExecutable> listAllowedExecutables() {
    std::lock_guard<std::mutex> lk(g_allowlistMutex);
    std::vector<RegisteredExecutable> out;
    out.reserve(g_allowedByExact.size());
    for (const auto& kv : g_allowedByExact) {
        out.push_back(kv.second);
    }
    std::sort(out.begin(), out.end(), [](const RegisteredExecutable& a, const RegisteredExecutable& b) {
        return a.exact_path < b.exact_path;
    });
    return out;
}

std::vector<std::string> listObservedExecutions() {
    std::lock_guard<std::mutex> lk(g_allowlistMutex);
    return g_observedExecutions;
}

bool isForbiddenHostPath(const std::string& rawPath) {
    if (rawPath.empty()) return false;
    std::string lex = lexicalNormFsPath(rawPath);
    if (matchesForbiddenPrefix(lex)) return true;
    std::string can = canonicalizeFsPath(rawPath, false);
    if (matchesForbiddenPrefix(can)) return true;
    return false;
}

void fsGateAddForbiddenDir(const std::string& path) {
    if (path.empty()) return;
    std::string lex = lexicalNormFsPath(path);
    if (lex.empty() || lex == "/" || (lex.size() == 3 && lex[1] == ':' && lex[2] == '/')) return;
    std::unique_lock<std::shared_mutex> lk(g_forbiddenDirsMutex);
    pushUniqueStr(g_extraForbiddenDirs, lex);
}

void assertNotForbiddenHostPath(const char* op, const std::string& rawPath) {
    if (rawPath.empty()) return;
    if (isForbiddenHostPath(rawPath)) {
        std::fprintf(stderr,
            "FATAL [E_FORBIDDEN_HOST_DIR]: C++20 microkernel aborted forbidden access!\n"
            "  op   : %s\n"
            "  path : %s\n"
            "  rule : /tmp, /var/tmp, and /root/.cache are permanently banned and unrequestable.\n",
            op ? op : "<unknown>", rawPath.c_str());
        std::fflush(stderr);
        std::abort();
    }
}

void fsGateConfigure(const std::string& storeRoot, const std::vector<std::string>& extraReadRoots) {
    assertNotForbiddenHostPath("fs_gate_configure", storeRoot);
    std::string canStore = canonicalizeFsPath(storeRoot, false);
    // Canonicalize ALL extraReadRoots BEFORE acquiring g_fsGateMutex (avoids re-locking g_fsGateMutex!).
    std::vector<std::string> canExtra;
    canExtra.reserve(extraReadRoots.size());
    for (const auto& r : extraReadRoots) {
        if (!r.empty() && !isForbiddenHostPath(r)) {
            canExtra.push_back(canonicalizeFsPath(r, false));
        }
    }
    std::unique_lock<std::shared_mutex> lk(g_fsGateMutex);
    g_fsGateStoreRoot = canStore;
    g_fsGateWriteRoots.clear();
    g_fsGateReadRoots.clear();
    invalidateFsGateDirCacheUnlocked();
    if (!canStore.empty()) {
        pushUniqueStr(g_fsGateWriteRoots, canStore);
        pushUniqueStr(g_fsGateReadRoots, canStore);
    }
    for (const auto& cr : canExtra) {
        pushUniqueStr(g_fsGateReadRoots, cr);
    }
    // Built-in microkernel self-introspection & host_id read-only paths (never writable).
    pushUniqueStr(g_fsGateReadRoots, "/proc/self");
    pushUniqueStr(g_fsGateExactReadFiles, "/etc/hostname");
    pushUniqueStr(g_fsGateExactReadFiles, "/etc/machine-id");
    g_fsGateConfigured.store(true, std::memory_order_release);
}

void fsGateAllowRead(const std::string& path) {
    if (path.empty()) return;
    std::string lex = lexicalNormFsPath(path);
    if (matchesForbiddenPrefix(lex)) assertNotForbiddenHostPath("fs_gate_allow_read", path);
    std::string can = canonicalizeFsPathFast(lex, false);
    if (matchesForbiddenPrefix(can)) assertNotForbiddenHostPath("fs_gate_allow_read", can);
    {
        std::shared_lock<std::shared_mutex> rlk(g_fsGateMutex);
        bool hasLex = false, hasCan = (can == lex);
        for (const auto& existing : g_fsGateReadRoots) {
            if (existing == lex) hasLex = true;
            if (existing == can) hasCan = true;
            if (hasLex && hasCan) return;
        }
    }
    std::unique_lock<std::shared_mutex> lk(g_fsGateMutex);
    pushUniqueStr(g_fsGateReadRoots, lex);
    pushUniqueStr(g_fsGateReadRoots, can);
}

void fsGateAllowWrite(const std::string& path) {
    if (path.empty()) return;
    std::string lex = lexicalNormFsPath(path);
    if (matchesForbiddenPrefix(lex)) assertNotForbiddenHostPath("fs_gate_allow_write", path);
    std::string can = canonicalizeFsPathFast(lex, false);
    if (matchesForbiddenPrefix(can)) assertNotForbiddenHostPath("fs_gate_allow_write", can);
    std::unique_lock<std::shared_mutex> lk(g_fsGateMutex);
    pushUniqueStr(g_fsGateWriteRoots, lex);
    pushUniqueStr(g_fsGateWriteRoots, can);
    pushUniqueStr(g_fsGateReadRoots, lex);
    pushUniqueStr(g_fsGateReadRoots, can);
}

void fsGateRevokeWrite(const std::string& path) {
    if (path.empty()) return;
    std::string lex = lexicalNormFsPath(path);
    std::string can = canonicalizeFsPathFast(lex, false);
    std::unique_lock<std::shared_mutex> lk(g_fsGateMutex);
    auto eraseKey = [&](std::vector<std::string>& v, const std::string& k) {
        if (k == g_fsGateStoreRoot) return;  // never revoke primary store root
        v.erase(std::remove(v.begin(), v.end(), k), v.end());
    };
    eraseKey(g_fsGateWriteRoots, lex);
    eraseKey(g_fsGateWriteRoots, can);
}

void fsGateSetEnforced(bool enabled) {
    g_fsGateEnforced.store(enabled, std::memory_order_release);
}

bool fsGateIsEnforced() {
    return g_fsGateEnforced.load(std::memory_order_acquire);
}

std::string fastCanonicalizeFsPath(const std::string& rawPath, bool checkParentOnly) {
    return canonicalizeFsPath(rawPath, checkParentOnly);
}

void assertFsGateAllowed(const char* op, const std::string& rawPath, bool isWrite, bool checkParentOnly) {
    if (rawPath.empty()) return;
    std::string lex = lexicalNormFsPath(rawPath);
    // Targeted subtree invalidation of directory canonicalization cache on operations that mutate
    // directory/symlink structure — NEVER wipes unrelated cached roots across parallel workers!
    if (isWrite && op && (std::strncmp(op, "fs.rm", 5) == 0 ||
                          std::strncmp(op, "fs.rename", 9) == 0 ||
                          std::strncmp(op, "fs.symlink", 10) == 0)) {
        std::unique_lock<std::shared_mutex> lk(g_fsGateMutex);
        invalidateFsGateDirCacheForUnlocked(lex);
    }

    if (matchesForbiddenPrefix(lex)) {
        std::fprintf(stderr,
            "FATAL [E_FORBIDDEN_HOST_DIR]: C++20 microkernel aborted forbidden access!\n"
            "  op   : %s\n"
            "  path : %s\n"
            "  rule : /tmp, /var/tmp, and /root/.cache are permanently banned and unrequestable.\n",
            op ? op : "<unknown>", rawPath.c_str());
        std::fflush(stderr);
        std::abort();
    }

    std::string canon = canonicalizeFsPathFast(lex, checkParentOnly);
    if (matchesForbiddenPrefix(canon)) {
        std::fprintf(stderr,
            "FATAL [E_FORBIDDEN_HOST_DIR]: C++20 microkernel aborted forbidden access (resolved symlink)!\n"
            "  op   : %s\n"
            "  path : %s (canonical: %s)\n"
            "  rule : /tmp, /var/tmp, and /root/.cache are permanently banned and unrequestable.\n",
            op ? op : "<unknown>", rawPath.c_str(), canon.c_str());
        std::fflush(stderr);
        std::abort();
    }

    // 2. When Store FS Gate is configured & enforced, abort on any undeclared outside-store access!
    if (!g_fsGateEnforced.load(std::memory_order_acquire) ||
        !g_fsGateConfigured.load(std::memory_order_acquire)) {
        return;
    }

    std::shared_lock<std::shared_mutex> lk(g_fsGateMutex);
    auto inList = [&](const std::vector<std::string>& roots) -> bool {
        for (const auto& r : roots) {
            if (pathWithinRootKey(canon, r)) return true;
        }
        return false;
    };

    if (isWrite) {
        if (inList(g_fsGateWriteRoots)) return;
    } else {
        if (inList(g_fsGateWriteRoots) || inList(g_fsGateReadRoots)) return;
        for (const auto& exactFile : g_fsGateExactReadFiles) {
            if (canon == exactFile || lex == exactFile) return;
        }
    }

    std::fprintf(stderr,
        "FATAL [E_OUTSIDE_STORE_ACCESS_FORBIDDEN]: C++20 microkernel aborted undeclared filesystem %s outside --store!\n"
        "  op        : %s\n"
        "  raw_path  : %s\n"
        "  canonical : %s\n"
        "  store     : %s\n"
        "  rule      : Non-system installs may ONLY access --store; external access requires explicit permission on a conventional system directory.\n",
        isWrite ? "WRITE" : "READ",
        op ? op : "<unknown>",
        rawPath.c_str(),
        canon.c_str(),
        g_fsGateStoreRoot.c_str());
    std::fflush(stderr);
    std::abort();
}

[[noreturn]] void fatalAbort(const std::string& code, const std::string& message) {
    std::fprintf(stderr, "FATAL [%s]: %s\n", code.c_str(), message.c_str());
    std::fflush(stderr);
    std::abort();
}

}  // namespace gcpkg
