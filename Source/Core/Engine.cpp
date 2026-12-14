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
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <iostream>
#include <limits>
#include <mutex>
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
            exitCode = execute(o).code;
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
            ExecResult r = execute(o);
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
    std::error_code ec;
    auto n = fs::file_size(fsPathFromUtf8(path), ec);
    lua_pushinteger(L, ec ? 0 : static_cast<lua_Integer>(n));
    return 1;
}

int l_mtime(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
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

int l_write(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertNotFormalRealMutation("fs.write", path);
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 2, &len);
    std::FILE* fp = openUtf8File(path, "wb");
    if (!fp) return luaL_error(L, "cannot write %s: %s", path, std::strerror(errno));
    bool ok = (len == 0) || (std::fwrite(data, 1, len, fp) == len);
    if (std::fclose(fp) != 0) ok = false;
    if (!ok) return luaL_error(L, "write failed for %s: %s", path, std::strerror(errno));
    lua_pushboolean(L, 1);
    return 1;
}

int l_append(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertNotFormalRealMutation("fs.append", path);
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 2, &len);
    std::FILE* fp = openUtf8File(path, "ab");
    if (!fp) return luaL_error(L, "cannot append to %s: %s", path, std::strerror(errno));
    bool ok = (len == 0) || (std::fwrite(data, 1, len, fp) == len);
    if (std::fclose(fp) != 0) ok = false;
    if (!ok) return luaL_error(L, "append failed for %s: %s", path, std::strerror(errno));
    lua_pushboolean(L, 1);
    return 1;
}

int l_mkdir(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    assertNotFormalRealMutation("fs.mkdir", path);
    std::error_code ec;
    fs::create_directories(fsPathFromUtf8(path), ec);
    lua_pushboolean(L, ec ? 0 : 1);
    return 1;
}

int l_rm(lua_State* L) {
    std::string raw = luaL_checkstring(L, 1);
    assertNotFormalRealMutation("fs.rm", raw.c_str());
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
        lua_pushboolean(L, ec ? 0 : 1);
        return 1;
    }
    fs::remove_all(p, ec);
    lua_pushboolean(L, ec ? 0 : 1);
    return 1;
}

int l_copy(lua_State* L) {
    const char* src = luaL_checkstring(L, 1);
    const char* dst = luaL_checkstring(L, 2);
    assertNotFormalRealMutation("fs.copy", dst);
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
    lua_pushboolean(L, ok ? 1 : 0);
    return 1;
}

int l_rename(lua_State* L) {
    const char* src = luaL_checkstring(L, 1);
    const char* dst = luaL_checkstring(L, 2);
    assertNotFormalRealMutation("fs.rename", dst);
#if defined(_WIN32)
    std::wstring srcW = utf8ToWide(src);
    std::wstring dstW = utf8ToWide(dst);
    BOOL ok = MoveFileExW(srcW.c_str(), dstW.c_str(),
                          MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH);
    lua_pushboolean(L, ok ? 1 : 0);
    return 1;
#else
    std::error_code ec;
    fs::rename(fsPathFromUtf8(src), fsPathFromUtf8(dst), ec);
    lua_pushboolean(L, ec ? 0 : 1);
    return 1;
#endif
}

int l_fsync_file(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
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
    std::error_code ec;
    bool r = fs::is_directory(fsPathFromUtf8(luaL_checkstring(L, 1)), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_isfile(lua_State* L) {
    std::error_code ec;
    bool r = fs::is_regular_file(fsPathFromUtf8(luaL_checkstring(L, 1)), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_exists(lua_State* L) {
    std::error_code ec;
    bool r = fs::exists(fsPathFromUtf8(luaL_checkstring(L, 1)), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_is_symlink(lua_State* L) {
    std::error_code ec;
    std::string raw = stripTrailingSeparators(luaL_checkstring(L, 1));
    bool r = fs::is_symlink(fsPathFromUtf8(raw), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_listdir(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    std::vector<std::string> names;
    std::error_code ec;
    for (const auto& entry : fs::directory_iterator(fsPathFromUtf8(path), ec)) {
        if (ec) break;
        auto u8 = entry.path().filename().u8string();
        names.emplace_back(reinterpret_cast<const char*>(u8.data()), u8.size());
    }
    std::sort(names.begin(), names.end());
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
    std::error_code ec;
    fs::path r = fs::weakly_canonical(fsPathFromUtf8(p), ec);
    std::string out = p;
    if (!ec) {
        auto u8 = r.generic_u8string();
        out.assign(reinterpret_cast<const char*>(u8.data()), u8.size());
    }
    lua_pushlstring(L, out.data(), out.size());
    return 1;
}

int l_symlink(lua_State* L) {
    std::string target = luaL_checkstring(L, 1);
    std::string link = stripTrailingSeparators(luaL_checkstring(L, 2));
    assertNotFormalRealMutation("fs.symlink", link.c_str());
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
    std::string hex;
    if (!Sha256::hashFile(path, hex)) {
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
    char errBuf[512] = {0};
    bool ok = false;
    {
        try {
            std::string content;
            if (!readAllUtf8File(path, content)) {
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
    std::fprintf(out, "[gcpkg:%s] %s\n", level, msg);
    std::fflush(out);
    return 0;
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
#if defined(_WIN32)
    std::string content;
    if (!readAllUtf8File(path.c_str(), content)) {
        lua_pushfstring(L, "cannot open %s", path.c_str());
        return false;
    }
    std::string chunkName = "@" + path;
    // Strictly enforce text-only mode "t" to forbid untrusted binary Lua bytecode chunks.
    if (luaL_loadbufferx(L, content.data(), content.size(), chunkName.c_str(), "t") != LUA_OK) {
        return false;
    }
#else
    if (luaL_loadfilex(L, path.c_str(), "t") != LUA_OK) {
        return false;
    }
#endif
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
    reg(L, c, "lock_file", l_lock_file);
    reg(L, c, "unlock_file", l_unlock_file);
    // 2. Filesystem & time
    reg(L, c, "now", l_now);
    reg(L, c, "now_ms", l_now_ms);
    reg(L, c, "size", l_size);
    reg(L, c, "mtime", l_mtime);
    reg(L, c, "read", l_read);
    reg(L, c, "read_head", l_read_head);
    reg(L, c, "write", l_write);
    reg(L, c, "append", l_append);
    reg(L, c, "mkdir", l_mkdir);
    reg(L, c, "rm", l_rm);
    reg(L, c, "copy", l_copy);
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
    // 4. Raw host bootstrap facts
    reg(L, c, "arch", l_arch);
    reg(L, c, "os", l_os);
    reg(L, c, "uname", l_uname);
    reg(L, c, "path_sep", l_path_sep);
    reg(L, c, "nproc", l_nproc);
    reg(L, c, "pid", l_pid);
    reg(L, c, "log", l_log);
    reg(L, c, "set_verbose", l_set_verbose);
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
        gcpkg::printLuaError(L);
        lua_close(L);
        return 1;
    }
    int code = 0;
    if (lua_isinteger(L, -1)) code = static_cast<int>(lua_tointeger(L, -1));
    else if (lua_isboolean(L, -1)) code = lua_toboolean(L, -1) ? 0 : 1;
    lua_close(L);
    return code;
}
