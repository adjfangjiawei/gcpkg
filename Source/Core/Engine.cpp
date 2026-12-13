// gcpkg C++ runtime.
//
// Design: this binary is a fast, thread-safe C++ microkernel embedding Lua 5.4
// in a sandboxed environment. It exposes high-speed native OS, crypto, JSON,
// YAML, filesystem, and multi-VM concurrency primitives (`gcpkg.sys.*`) and
// hands control to `lua/main.lua`. All package-manager policy -- ports,
// features, build systems, triplets, install channels -- stays data/Lua driven.
#include <lua.hpp>
#include <yaml-cpp/yaml.h>

#include <sys/stat.h>
#include <unistd.h>
#if defined(_WIN32)
#include <windows.h>
#else
#include <dlfcn.h>
#endif

#include <algorithm>
#include <cctype>
#include <cerrno>
#include <chrono>
#include <cmath>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <limits>
#include <mutex>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

#include "BuiltinIO.h"
#include "FastJson.h"
#include "PluginABI.h"
#include "Process.h"
#include "Scheduler.h"

namespace fs = std::filesystem;

namespace gcpkg {

namespace {

char kEnvKey = 0;
char kLoadedKey = 0;
std::mutex g_logMutex;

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

bool parseExec(lua_State* L, bool capture, ExecOptions& o, std::string& err) {
    int idx = lua_absindex(L, 1);
    if (!lua_istable(L, idx)) {
        err = "exec options must be a table";
        return false;
    }
    o.capture = capture;

    lua_getfield(L, idx, "cmd");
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
            // Never call luaL_checkstring on key in-place (UB for lua_next on numeric keys).
            if (lua_type(L, -2) == LUA_TSTRING && lua_isstring(L, -1)) {
                o.env[lua_tostring(L, -2)] = lua_tostring(L, -1);
            }
            lua_pop(L, 1);
        }
    }
    lua_pop(L, 1);
    return true;
}

// ---------------------------------------------------------------- sys.exec --

int l_exec(lua_State* L) {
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
                for (const auto& a : o.argv) {
                    line += " " + a;
                }
                std::lock_guard<std::mutex> lock(g_logMutex);
                std::cout << line << std::endl;
            }
            exitCode = execute(o).code;
        }
    }
    if (hasErr) {
        return luaL_error(L, "%s", errBuf);
    }
    lua_pushinteger(L, exitCode);
    return 1;
}

int l_capture(lua_State* L) {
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
        }
    }
    if (hasErr) {
        return luaL_error(L, "%s", errBuf);
    }
    return 2;
}

int l_spawn_bg(lua_State* L) {
    char errBuf[256] = {0};
    bool hasErr = false;
    int64_t pid = -1;
    {
        ExecOptions o;
        std::string err;
        if (!parseExec(L, false, o, err)) {
            std::snprintf(errBuf, sizeof(errBuf), "%s", err.c_str());
            hasErr = true;
        } else {
            pid = spawnBackground(o);
        }
    }
    if (hasErr) {
        return luaL_error(L, "%s", errBuf);
    }
    lua_pushinteger(L, static_cast<lua_Integer>(pid));
    return 1;
}

int l_poll_pid(lua_State* L) {
    int64_t pid = static_cast<int64_t>(luaL_checkinteger(L, 1));
    bool running = false;
    int code = 0;
    pollProcess(pid, running, code);
    lua_pushboolean(L, running ? 1 : 0);
    if (running) lua_pushnil(L);
    else lua_pushinteger(L, code);
    return 2;
}

int l_stop_pid(lua_State* L) {
    int64_t pid = static_cast<int64_t>(luaL_checkinteger(L, 1));
    int timeoutMs = static_cast<int>(luaL_optinteger(L, 2, 2000));
    int code = stopProcess(pid, timeoutMs);
    lua_pushinteger(L, code);
    return 1;
}

int l_sleep_ms(lua_State* L) {
    int ms = static_cast<int>(luaL_optinteger(L, 1, 10));
    if (ms > 0) {
        std::this_thread::sleep_for(std::chrono::milliseconds(ms));
    }
    return 0;
}

// ---------------------------------------------------------------- filesystem --

int l_now(lua_State* L) {
    using namespace std::chrono;
    double seconds = duration<double>(steady_clock::now().time_since_epoch()).count();
    lua_pushnumber(L, seconds);
    return 1;
}

int l_size(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    std::error_code ec;
    auto n = fs::file_size(path, ec);
    lua_pushinteger(L, ec ? 0 : static_cast<lua_Integer>(n));
    return 1;
}

int l_mtime(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    struct stat st {};
    if (::stat(path, &st) != 0) {
        lua_pushinteger(L, 0);
        return 1;
    }
    lua_pushinteger(L, static_cast<lua_Integer>(st.st_mtime));
    return 1;
}

int l_read(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    std::FILE* fp = std::fopen(path, "rb");
    if (!fp) {
        lua_pushnil(L);
        lua_pushfstring(L, "cannot read %s", path);
        return 2;
    }
    std::string data;
    struct stat st {};
    // Note: pseudo-regular files such as /proc/cpuinfo report S_ISREG with st_size == 0;
    // only take the pre-sized fast path when st_size > 0, otherwise stream in chunks.
    if (::fstat(::fileno(fp), &st) == 0 && S_ISREG(st.st_mode) && st.st_size > 0) {
        data.resize(static_cast<std::size_t>(st.st_size));
        std::size_t total = 0;
        while (total < data.size()) {
            std::size_t got = std::fread(data.data() + total, 1, data.size() - total, fp);
            if (got == 0) break;
            total += got;
        }
        data.resize(total);
    } else {
        // Non-regular or 0-sized pseudo-files (e.g. /proc/*, /sys/*, pipes): stream in chunks.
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
    std::FILE* fp = std::fopen(path, "rb");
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

int l_write(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 2, &len);
    std::FILE* fp = std::fopen(path, "wb");
    if (!fp) {
        return luaL_error(L, "cannot write %s: %s", path, std::strerror(errno));
    }
    bool ok = (len == 0) || (std::fwrite(data, 1, len, fp) == len);
    if (std::fclose(fp) != 0) ok = false;
    if (!ok) {
        return luaL_error(L, "write failed for %s: %s", path, std::strerror(errno));
    }
    lua_pushboolean(L, 1);
    return 1;
}

int l_append(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 2, &len);
    std::FILE* fp = std::fopen(path, "ab");
    if (!fp) {
        return luaL_error(L, "cannot append to %s: %s", path, std::strerror(errno));
    }
    bool ok = (len == 0) || (std::fwrite(data, 1, len, fp) == len);
    if (std::fclose(fp) != 0) ok = false;
    if (!ok) {
        return luaL_error(L, "append failed for %s: %s", path, std::strerror(errno));
    }
    lua_pushboolean(L, 1);
    return 1;
}

int l_mkdir(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    std::error_code ec;
    fs::create_directories(path, ec);
    lua_pushboolean(L, ec ? 0 : 1);
    return 1;
}

int l_rm(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    std::error_code ec;
    fs::remove_all(path, ec);
    lua_pushboolean(L, ec ? 0 : 1);
    return 1;
}

int l_copy(lua_State* L) {
    const char* src = luaL_checkstring(L, 1);
    const char* dst = luaL_checkstring(L, 2);
    std::error_code ec;
    fs::path dstPath(dst);
    if (dstPath.has_parent_path()) {
        fs::create_directories(dstPath.parent_path(), ec);
    }
    bool ok = fs::copy_file(src, dstPath, fs::copy_options::overwrite_existing, ec) && !ec;
    lua_pushboolean(L, ok ? 1 : 0);
    return 1;
}

int l_rename(lua_State* L) {
    const char* src = luaL_checkstring(L, 1);
    const char* dst = luaL_checkstring(L, 2);
    std::error_code ec;
    fs::rename(src, dst, ec);
    lua_pushboolean(L, ec ? 0 : 1);
    return 1;
}

int l_chmod(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    mode_t mode = static_cast<mode_t>(luaL_checkinteger(L, 2));
    lua_pushboolean(L, ::chmod(path, mode) == 0 ? 1 : 0);
    return 1;
}

int l_isdir(lua_State* L) {
    std::error_code ec;
    bool r = fs::is_directory(luaL_checkstring(L, 1), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_isfile(lua_State* L) {
    std::error_code ec;
    bool r = fs::is_regular_file(luaL_checkstring(L, 1), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_exists(lua_State* L) {
    std::error_code ec;
    bool r = fs::exists(luaL_checkstring(L, 1), ec);
    lua_pushboolean(L, (!ec && r) ? 1 : 0);
    return 1;
}

int l_listdir(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    lua_newtable(L);
    std::error_code ec;
    lua_Integer i = 1;
    for (const auto& entry : fs::directory_iterator(path, ec)) {
        if (ec) break;
        std::string name = entry.path().filename().string();
        lua_pushlstring(L, name.data(), name.size());
        lua_rawseti(L, -2, i++);
    }
    return 1;
}

int l_walk_files(lua_State* L) {
    const char* root = luaL_checkstring(L, 1);
    std::vector<std::string> files;
    std::error_code ec;
    if (fs::is_directory(root, ec) && !ec) {
        fs::path rootPath(root);
        auto it = fs::recursive_directory_iterator(
            rootPath, fs::directory_options::skip_permission_denied, ec);
        for (; !ec && it != fs::recursive_directory_iterator(); it.increment(ec)) {
            std::error_code fec;
            if (it->is_regular_file(fec) && !fec) {
                fs::path rel = fs::relative(it->path(), rootPath, fec);
                if (!fec) {
                    files.push_back(rel.generic_string());
                }
            }
        }
    }
    std::sort(files.begin(), files.end());
    lua_createtable(L, static_cast<int>(files.size()), 0);
    for (std::size_t i = 0; i < files.size(); ++i) {
        lua_pushlstring(L, files[i].data(), files[i].size());
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

int l_cwd(lua_State* L) {
    std::error_code ec;
    fs::path p = fs::current_path(ec);
    std::string s = ec ? "." : p.string();
    lua_pushlstring(L, s.data(), s.size());
    return 1;
}

int l_realpath(lua_State* L) {
    std::string p = luaL_checkstring(L, 1);
    std::error_code ec;
    fs::path r = fs::weakly_canonical(p, ec);
    std::string out = ec ? p : r.string();
    lua_pushlstring(L, out.data(), out.size());
    return 1;
}

int l_symlink(lua_State* L) {
    std::string target = luaL_checkstring(L, 1);
    std::string link = luaL_checkstring(L, 2);
    std::error_code ec;
    fs::remove(link, ec);
    ec.clear();
    fs::create_symlink(target, link, ec);
    lua_pushboolean(L, ec ? 0 : 1);
    return 1;
}

int l_getenv(lua_State* L) {
    const char* name = luaL_checkstring(L, 1);
    const char* value = std::getenv(name);
    if (value) {
        lua_pushstring(L, value);
    } else {
        lua_pushnil(L);
    }
    return 1;
}

// ---------------------------------------------------------------- YAML ------

bool parseStrictInteger(const std::string& s, lua_Integer& out) {
    if (s.empty()) return false;
    std::size_t i = 0;
    if (s[0] == '-' || s[0] == '+') i = 1;
    if (i >= s.size()) return false;
    // Preserve leading-zero strings like "0123" as strings (except single "0").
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
        if (c == '.' && !hasDot && !hasExp) {
            hasDot = true;
            continue;
        }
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

bool pushYaml(lua_State* L, const YAML::Node& node, bool inSequence, std::string& err) {
    if (!lua_checkstack(L, 8)) {
        err = "yaml_parse stack overflow";
        return false;
    }
    if (!node || node.IsNull()) {
        if (inSequence) lua_pushboolean(L, 0);
        else lua_pushnil(L);
        return true;
    }
    if (node.IsSequence()) {
        lua_createtable(L, static_cast<int>(node.size()), 0);
        for (std::size_t i = 0; i < node.size(); ++i) {
            if (!pushYaml(L, node[i], true, err)) {
                lua_pop(L, 1);
                return false;
            }
            lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
        }
        return true;
    }
    if (node.IsMap()) {
        lua_createtable(L, 0, static_cast<int>(node.size()));
        for (auto it = node.begin(); it != node.end(); ++it) {
            if (!it->first.IsScalar()) continue;
            std::string key = it->first.Scalar();
            lua_pushlstring(L, key.data(), key.size());
            if (!pushYaml(L, it->second, false, err)) {
                lua_pop(L, 2);
                return false;
            }
            lua_rawset(L, -3);
        }
        return true;
    }
    std::string s = node.Scalar();
    if (node.Tag() == "!") {
        // Quoted scalar in yaml-cpp has tag "!" (or "!!str"); preserve as exact string.
        lua_pushlstring(L, s.data(), s.size());
        return true;
    }
    if (s == "true" || s == "True" || s == "TRUE") {
        lua_pushboolean(L, 1);
    } else if (s == "false" || s == "False" || s == "FALSE") {
        lua_pushboolean(L, 0);
    } else if (s == "null" || s == "Null" || s == "NULL" || s == "~") {
        if (inSequence) lua_pushboolean(L, 0);
        else lua_pushnil(L);
    } else if (node.Tag() != "!!str") {
        lua_Integer iv = 0;
        double dv = 0;
        if (parseStrictInteger(s, iv)) {
            lua_pushinteger(L, iv);
        } else if (parseStrictFloat(s, dv)) {
            lua_pushnumber(L, dv);
        } else {
            lua_pushlstring(L, s.data(), s.size());
        }
    } else {
        lua_pushlstring(L, s.data(), s.size());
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
            ok = pushYaml(L, root, false, err);
            if (!ok) {
                std::snprintf(errBuf, sizeof(errBuf), "YAML parse error: %s", err.c_str());
            }
        } catch (const YAML::Exception& e) {
            std::snprintf(errBuf, sizeof(errBuf), "YAML parse error: %s", e.what());
        }
    }
    if (!ok) {
        return luaL_error(L, "%s", errBuf);
    }
    return 1;
}

int l_yaml_parse_file(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    char errBuf[512] = {0};
    bool ok = false;
    {
        try {
            YAML::Node root = YAML::LoadFile(path);
            std::string err;
            ok = pushYaml(L, root, false, err);
            if (!ok) {
                std::snprintf(errBuf, sizeof(errBuf), "YAML parse error (%s): %s", path, err.c_str());
            }
        } catch (const YAML::Exception& e) {
            std::snprintf(errBuf, sizeof(errBuf), "YAML parse error (%s): %s", path, e.what());
        }
    }
    if (!ok) {
        return luaL_error(L, "%s", errBuf);
    }
    return 1;
}

// ---------------------------------------------------------------- misc ------

int l_arch(lua_State* L) {
#if defined(__x86_64__) || defined(_M_X64)
    lua_pushliteral(L, "x86_64");
#elif defined(__aarch64__) || defined(_M_ARM64)
    lua_pushliteral(L, "aarch64");
#elif defined(__arm__)
    lua_pushliteral(L, "arm");
#elif defined(__i386__)
    lua_pushliteral(L, "i386");
#else
    lua_pushliteral(L, "unknown");
#endif
    return 1;
}

int l_os(lua_State* L) {
#if defined(__APPLE__)
    lua_pushliteral(L, "darwin");
#elif defined(_WIN32)
    lua_pushliteral(L, "windows");
#else
    lua_pushliteral(L, "linux");
#endif
    return 1;
}

int l_nproc(lua_State* L) {
    unsigned int n = std::thread::hardware_concurrency();
    lua_pushinteger(L, n == 0 ? 1 : static_cast<lua_Integer>(n));
    return 1;
}

int l_compiler(lua_State* L) {
    // Pure microkernel: C++ engine NEVER hardcodes concrete compiler names.
    // Concrete compiler selection lives in toolchain plugin ports (`main.lua` binds `sys.compiler`).
    bool cxx = lua_isstring(L, 1) && std::string(lua_tostring(L, 1)) == "cxx";
    const char* explicitEnv = std::getenv(cxx ? "GCPKG_CXX" : "GCPKG_CC");
    if (explicitEnv && *explicitEnv) {
        lua_pushstring(L, explicitEnv);
        return 1;
    }
    const char* envName = cxx ? "CXX" : "CC";
    const char* v = std::getenv(envName);
    if (v && *v) {
        lua_pushstring(L, v);
        return 1;
    }
    lua_pushnil(L);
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

int l_wrapper_bin(lua_State* L) {
    RuntimeConfig* c = configOf(L);
    std::vector<std::string> candidates;
    if (const char* env = std::getenv("GCPKG_INTERCEPT_BIN")) {
        candidates.emplace_back(env);
    }
    candidates.push_back(c->exeDir + "/gcpkg-intercept");
    candidates.push_back(std::string(GCPKG_BINARY_ROOT) + "/bin/gcpkg-intercept");
    std::error_code ec;
    for (const auto& p : candidates) {
        ec.clear();
        if (fs::is_regular_file(p, ec) && !ec) {
            lua_pushlstring(L, p.data(), p.size());
            return 1;
        }
    }
    lua_pushlstring(L, candidates.front().data(), candidates.front().size());
    return 1;
}

// ---------------------------------------------------------------- loaders ---

bool callChunk(lua_State* L, const std::string& path) {
    if (luaL_loadfile(L, path.c_str()) != LUA_OK) {
        return false;
    }
    pushEnv(L);
    const char* up = lua_setupvalue(L, -2, 1);
    if (!up || std::strcmp(up, "_ENV") != 0) {
        lua_pop(L, 1);
        lua_pushfstring(L, "chunk '%s' has no _ENV upvalue", path.c_str());
        return false;
    }
    if (lua_pcall(L, 0, 1, 0) != LUA_OK) {
        return false;
    }
    return true;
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
        std::string rel = name;
        std::replace(rel.begin(), rel.end(), '.', '/');

        auto roots = c->snapshotRoots();
        std::vector<std::string> tried;
        std::error_code ec;
        bool loaded = false;
        for (const auto& root : roots) {
            for (const char* suffix : {".lua", "/init.lua"}) {
                std::string path = root + "/" + rel + suffix;
                tried.push_back(path);
                ec.clear();
                if (!fs::is_regular_file(path, ec) || ec) {
                    continue;
                }
                if (!callChunk(L, path)) {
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
            for (const auto& p : tried) {
                msg += p + "\n  ";
            }
            lua_pushlstring(L, msg.data(), msg.size());
            notFound = true;
        }
    }
    if (chunkFailed || notFound) {
        return lua_error(L);
    }
    return 1;
}

int l_loadchunk(lua_State* L) {
    const char* pathCStr = luaL_checkstring(L, 1);
    bool ok = false;
    {
        std::string path(pathCStr);
        ok = callChunk(L, path);
    }
    if (!ok) {
        return lua_error(L);
    }
    return 1;
}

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

const gcpkg_plugin_api_t g_pluginApi = {
    GCPKG_PLUGIN_ABI_VERSION,
    static_cast<uint32_t>(sizeof(gcpkg_plugin_api_t)),
    static_cast<int32_t>(LUA_VERSION_NUM),
    0,
    api_gettop, api_settop, api_type,
    api_pushnil, api_pushboolean, api_pushinteger, api_pushnumber,
    api_pushlstring, api_pushstring, api_pushcclosure,
    api_createtable, api_setfield, api_getfield, api_rawseti, api_rawgeti,
    api_toboolean, api_tointeger, api_tonumber, api_tolstring,
    api_checklstring, api_checkinteger, api_checknumber,
    api_raise_error,
};

int l_plugin_abi(lua_State* L) {
    lua_newtable(L);
    lua_pushinteger(L, GCPKG_PLUGIN_ABI_VERSION);
    lua_setfield(L, -2, "abi_version");
    lua_pushinteger(L, LUA_VERSION_NUM);
    lua_setfield(L, -2, "lua_version_num");
    lua_pushliteral(L, LUA_RELEASE);
    lua_setfield(L, -2, "lua_release");
#ifdef GCPKG_PLUGIN_INCLUDE_DIR
    lua_pushliteral(L, GCPKG_PLUGIN_INCLUDE_DIR);
    lua_setfield(L, -2, "plugin_include_dir");
#endif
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
    const char* reqSym = luaL_checkstring(L, 2);
    const char* abiMode = luaL_optstring(L, 3, "gcpkg_vtable");
    if (!reqSym || !*reqSym) {
        return luaL_error(L, "gcpkg.sys.load_plugin: explicit entrypoint symbol name is required");
    }
    bool useVtable = (std::strcmp(abiMode, "gcpkg_vtable") == 0);
    bool useLuaCapi = (std::strcmp(abiMode, "lua_capi") == 0);
    if (!useVtable && !useLuaCapi) {
        return luaL_error(L, "gcpkg.sys.load_plugin: unsupported abi_mode '%s' (expected 'gcpkg_vtable' or 'lua_capi')", abiMode);
    }
    void* rawFn = nullptr;
    std::string errMsg;
    {
        std::error_code ec;
        fs::path p(rawPath);
        fs::path can = fs::weakly_canonical(p, ec);
        std::string pathStr = ec ? p.string() : can.string();
        if (!fs::is_regular_file(pathStr, ec) || ec) {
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
                    handle = static_cast<void*>(LoadLibraryA(pathStr.c_str()));
                    if (!handle) {
                        errMsg = "LoadLibrary failed for native plugin: " + pathStr;
                    }
#else
                    handle = dlopen(pathStr.c_str(), RTLD_NOW | RTLD_LOCAL);
                    if (!handle) {
                        const char* de = dlerror();
                        errMsg = std::string("dlopen failed for native plugin '") + pathStr + "': " + (de ? de : "unknown");
                    }
#endif
                    if (handle) {
                        g_pluginHandles[pathStr] = handle;
                    }
                }
            }
            if (handle) {
#if defined(_WIN32)
                rawFn = reinterpret_cast<void*>(GetProcAddress(static_cast<HMODULE>(handle), reqSym));
#else
                rawFn = dlsym(handle, reqSym);
#endif
                if (!rawFn) {
                    errMsg = std::string("native plugin '") + pathStr + "' does not export symbol '" + reqSym + "'";
                }
            }
        }
    }
    if (!rawFn) {
        return luaL_error(L, "%s", errMsg.c_str());
    }
    if (useVtable) {
        auto vfn = reinterpret_cast<gcpkg_plugin_vtable_entry_t>(rawFn);
        int nret = vfn(&g_pluginApi, L);
        return nret > 0 ? nret : 0;
    }
    lua_pushcfunction(L, reinterpret_cast<lua_CFunction>(rawFn));
    lua_call(L, 0, 1);
    return 1;
}

void createEnv(lua_State* L, RuntimeConfig* c) {
    lua_newtable(L);
    int e = lua_absindex(L, -1);

    const char* allowed[] = {"assert",  "error",         "ipairs", "pairs",
                            "next",    "select",        "tonumber", "tostring",
                            "type",    "pcall",         "xpcall", "setmetatable",
                            "getmetatable", "rawget",    "rawset", "rawequal",
                            "rawlen",  "table",         "string", "math",
                            "utf8",    "print",         "warn"};
    for (const char* name : allowed) {
        lua_getglobal(L, name);
        lua_setfield(L, e, name);
    }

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

    lua_newtable(L);
    int g = lua_absindex(L, -1);

    lua_newtable(L);
    reg(L, c, "exec", l_exec);
    reg(L, c, "capture", l_capture);
    reg(L, c, "spawn_bg", l_spawn_bg);
    reg(L, c, "poll_pid", l_poll_pid);
    reg(L, c, "stop_pid", l_stop_pid);
    reg(L, c, "sleep_ms", l_sleep_ms);
    reg(L, c, "now", l_now);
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
    reg(L, c, "chmod", l_chmod);
    reg(L, c, "isdir", l_isdir);
    reg(L, c, "isfile", l_isfile);
    reg(L, c, "exists", l_exists);
    reg(L, c, "listdir", l_listdir);
    reg(L, c, "walk_files", l_walk_files);
    reg(L, c, "cwd", l_cwd);
    reg(L, c, "realpath", l_realpath);
    reg(L, c, "symlink", l_symlink);
    reg(L, c, "getenv", l_getenv);
    reg(L, c, "yaml_parse", l_yaml_parse);
    reg(L, c, "yaml_parse_file", l_yaml_parse_file);
    reg(L, c, "json_encode", l_json_encode);
    reg(L, c, "json_decode", l_json_decode);
    reg(L, c, "arch", l_arch);
    reg(L, c, "os", l_os);
    reg(L, c, "nproc", l_nproc);
    reg(L, c, "compiler", l_compiler);
    reg(L, c, "log", l_log);
    reg(L, c, "set_verbose", l_set_verbose);
    reg(L, c, "roots", l_roots);
    reg(L, c, "add_root", l_add_root);
    reg(L, c, "share", l_share);
    reg(L, c, "lua_root", l_lua_root);
    reg(L, c, "exe", l_exe);
    reg(L, c, "wrapper_bin", l_wrapper_bin);
    reg(L, c, "loadchunk", l_loadchunk);
    reg(L, c, "load_plugin", l_load_plugin);
    reg(L, c, "plugin_abi", l_plugin_abi);
    reg(L, c, "builtin_extract", l_builtin_extract);
    reg(L, c, "builtin_download", l_builtin_download);
    reg(L, c, "builtin_sha256", l_builtin_sha256);
    reg(L, c, "sha256_str", l_builtin_sha256_str);
    reg(L, c, "builtin_capabilities", l_builtin_capabilities);
    reg(L, c, "parallel_exec", l_parallel_exec);
    reg(L, c, "parallel_download", l_parallel_download);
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
    lua_pushliteral(L, "0.2.0");
    lua_setfield(L, g, "version");

    lua_setfield(L, e, "gcpkg");

    lua_pushvalue(L, e);
    lua_setfield(L, e, "_G");

    lua_pushlightuserdata(L, &kEnvKey);
    lua_pushvalue(L, e);
    lua_rawset(L, LUA_REGISTRYINDEX);
}

std::string findShare(const std::string& exe) {
    std::vector<std::string> candidates;
    if (const char* env = std::getenv("GCPKG_SHARE")) {
        candidates.emplace_back(env);
    }
    fs::path exeDir = fs::path(exe).parent_path();
    candidates.push_back((exeDir / ".." / "share" / "gcpkg").lexically_normal().string());
    candidates.push_back((exeDir / ".." / "..").lexically_normal().string());
    candidates.push_back(GCPKG_SOURCE_ROOT);
    std::error_code ec;
    candidates.push_back(fs::current_path(ec).string());
    for (const auto& p : candidates) {
        ec.clear();
        if (fs::is_regular_file(fs::path(p) / "lua" / "main.lua", ec) && !ec) {
            fs::path can = fs::weakly_canonical(p, ec);
            return ec ? p : can.string();
        }
    }
    return candidates.back();
}

std::vector<std::string> initialRoots(const std::string& share) {
    std::vector<std::string> roots;
    if (const char* env = std::getenv("GCPKG_LUA_PATH")) {
        std::string s(env);
        std::size_t start = 0;
        while (start <= s.size()) {
            std::size_t pos = s.find(':', start);
            std::string part = s.substr(start, pos == std::string::npos ? std::string::npos : pos - start);
            if (!part.empty()) {
                roots.push_back(part);
            }
            if (pos == std::string::npos) break;
            start = pos + 1;
        }
    }
    roots.push_back(share + "/lua");
    std::error_code ec;
    std::string cwd = fs::current_path(ec).string();
    if (!cwd.empty()) {
        roots.push_back(cwd + "/lua");
        roots.push_back(cwd + "/.gcpkg/lua");
    }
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

lua_State* createSandboxedState(RuntimeConfig* cfg) {
    lua_State* L = luaL_newstate();
    if (!L) return nullptr;
    luaL_openlibs(L);
    createEnv(L, cfg);
    lua_pop(L, 1);  // pop sandbox E
    return L;
}

bool callSandboxedModuleFn(lua_State* L, const std::string& moduleName,
                           const std::string& fnName, int nargs) {
    // Stack on entry: [..., arg1, ..., argN]
    int firstArg = lua_gettop(L) - nargs + 1;
    pushEnv(L);
    lua_getfield(L, -1, "require");
    lua_remove(L, -2);  // remove env
    lua_pushlstring(L, moduleName.data(), moduleName.size());
    if (lua_pcall(L, 1, 1, 0) != LUA_OK) {
        // Leave error message on top after removing original args.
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
    lua_remove(L, -2);  // remove module table
    if (!lua_isfunction(L, -1)) {
        lua_pop(L, 1);
        lua_pushfstring(L, "module '%s' has no function '%s'", moduleName.c_str(), fnName.c_str());
        lua_insert(L, firstArg);
        lua_settop(L, firstArg);
        return false;
    }
    lua_insert(L, firstArg);  // move fn below arg1..argN
    return lua_pcall(L, nargs, 1, 0) == LUA_OK;
}

}  // namespace gcpkg

int gcpkg_main(int argc, char** argv) {
#if defined(SIGPIPE)
    std::signal(SIGPIPE, SIG_IGN);
#endif
    std::string exe = (argc > 0 && argv[0]) ? argv[0] : "gcpkg";
#if defined(__linux__)
    {
        char buf[4096];
        ssize_t n = ::readlink("/proc/self/exe", buf, sizeof(buf) - 1);
        if (n > 0) {
            buf[n] = '\0';
            exe = buf;
        }
    }
#endif
    std::error_code ec;
    fs::path canExe = fs::weakly_canonical(exe, ec);
    if (!ec) exe = canExe.string();

    gcpkg::RuntimeConfig c;
    c.exe = exe;
    c.exeDir = fs::path(exe).parent_path().string();
    c.share = gcpkg::findShare(exe);
    c.roots = gcpkg::initialRoots(c.share);
    c.verbose.store(gcpkg::envTruthy("GCPKG_VERBOSE"), std::memory_order_relaxed);
    for (int i = 1; i < argc; ++i) {
        c.args.emplace_back(argv[i]);
    }

    lua_State* L = gcpkg::createSandboxedState(&c);
    if (!L) {
        std::fprintf(stderr, "gcpkg: cannot create Lua state\n");
        return 2;
    }

    std::string mainPath = c.share + "/lua/main.lua";
    ec.clear();
    if (!fs::is_regular_file(mainPath, ec) || ec) {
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
    int rc = 0;
    if (lua_pcall(L, 1, 1, 0) != LUA_OK) {
        gcpkg::printLuaError(L);
        rc = 1;
    } else {
        rc = lua_isinteger(L, -1) ? static_cast<int>(lua_tointeger(L, -1)) : 0;
    }
    lua_close(L);
    return rc;
}
