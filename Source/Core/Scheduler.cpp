#include "Scheduler.h"

#include "LuaValue.h"
#include "Process.h"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <queue>
#include <string>
#include <thread>
#include <unordered_map>
#include <unordered_set>
#include <vector>
#if defined(_WIN32)
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace fs = std::filesystem;

namespace gcpkg {

namespace {

std::mutex g_jobserverMu;
std::condition_variable g_jobserverCv;
int g_jobserverMax = 0;     // 0 = disabled outside parallel_dag
int g_jobserverActive = 0;

struct JobserverScope {
    int prevMax = 0;
    explicit JobserverScope(int budget) {
        std::lock_guard<std::mutex> lk(g_jobserverMu);
        prevMax = g_jobserverMax;
        g_jobserverMax = budget > 0 ? budget : 0;
        g_jobserverCv.notify_all();
    }
    ~JobserverScope() {
        std::lock_guard<std::mutex> lk(g_jobserverMu);
        g_jobserverMax = prevMax;
        g_jobserverCv.notify_all();
    }
};

#if defined(_WIN32)
fs::path schedFsPath(const std::string& s) {
    if (s.empty()) return fs::path();
    int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), nullptr, 0);
    if (n <= 0) return fs::path(s);
    std::wstring w(static_cast<std::size_t>(n), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), w.data(), n);
    return fs::path(w);
}
#else
fs::path schedFsPath(const std::string& s) {
    return fs::path(s);
}
#endif

std::string pathToUtf8(const fs::path& p) {
    auto u8 = p.generic_u8string();
    return std::string(reinterpret_cast<const char*>(u8.data()), u8.size());
}

std::string filenameToUtf8(const fs::path& p) {
    auto u8 = p.filename().u8string();
    return std::string(reinterpret_cast<const char*>(u8.data()), u8.size());
}

RuntimeConfig* runtimeConfigOf(lua_State* L) {
    return static_cast<RuntimeConfig*>(lua_touserdata(L, lua_upvalueindex(1)));
}

int defaultJobs(int requested, int maxItems) {
    int hw = static_cast<int>(std::thread::hardware_concurrency());
    if (hw < 1) hw = 1;
    int j = requested > 0 ? requested : hw;
    if (maxItems > 0 && j > maxItems) j = maxItems;
    if (j < 1) j = 1;
    return j;
}

std::string optFieldStr(lua_State* L, int idx, const char* key, const std::string& def = "") {
    if (!lua_istable(L, idx)) return def;
    lua_getfield(L, idx, key);
    std::string out = def;
    if (lua_isstring(L, -1)) out = lua_tostring(L, -1);
    lua_pop(L, 1);
    return out;
}

bool optFieldBool(lua_State* L, int idx, const char* key, bool def = false) {
    if (!lua_istable(L, idx)) return def;
    lua_getfield(L, idx, key);
    bool out = def;
    if (lua_isboolean(L, -1)) out = lua_toboolean(L, -1) != 0;
    lua_pop(L, 1);
    return out;
}

int optFieldInt(lua_State* L, int idx, const char* key, int def = 0) {
    if (!lua_istable(L, idx)) return def;
    lua_getfield(L, idx, key);
    int out = def;
    if (lua_isinteger(L, -1)) out = static_cast<int>(lua_tointeger(L, -1));
    else if (lua_isnumber(L, -1)) out = static_cast<int>(lua_tonumber(L, -1));
    lua_pop(L, 1);
    return out;
}

int64_t optFieldInt64(lua_State* L, int idx, const char* key, int64_t def = 0) {
    if (!lua_istable(L, idx)) return def;
    lua_getfield(L, idx, key);
    int64_t out = def;
    if (lua_isinteger(L, -1)) out = static_cast<int64_t>(lua_tointeger(L, -1));
    else if (lua_isnumber(L, -1)) out = static_cast<int64_t>(lua_tonumber(L, -1));
    lua_pop(L, 1);
    return out;
}

ExecOptions parseExecTask(lua_State* L, int idx) {
    idx = lua_absindex(L, idx);
    ExecOptions o;
    o.capture = optFieldBool(L, idx, "capture", false);
    o.merge_stderr = optFieldBool(L, idx, "merge_stderr", false);
    o.clean_env = optFieldBool(L, idx, "clean_env", false);
    o.new_pgroup = optFieldBool(L, idx, "new_pgroup", true);
    o.quiet = optFieldBool(L, idx, "quiet", false);
    o.cwd = optFieldStr(L, idx, "cwd");
    o.log = optFieldStr(L, idx, "log");

    lua_getfield(L, idx, "cmd");
    if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        lua_getfield(L, idx, "argv");
    }
    if (lua_istable(L, -1)) {
        lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, -1));
        for (lua_Integer i = 1; i <= n; ++i) {
            lua_rawgeti(L, -1, i);
            if (lua_isstring(L, -1)) {
                o.argv.emplace_back(lua_tostring(L, -1));
            }
            lua_pop(L, 1);
        }
    } else if (lua_isstring(L, -1)) {
        o.argv.emplace_back(lua_tostring(L, -1));
    }
    lua_pop(L, 1);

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
        o.limits.memory_mb = optFieldInt64(L, -1, "memory_mb", 0);
        o.limits.cpu_seconds = optFieldInt64(L, -1, "cpu_seconds", 0);
        o.limits.max_fds = optFieldInt64(L, -1, "max_fds", 0);
        o.limits.max_pids = optFieldInt64(L, -1, "max_pids", 0);
    }
    lua_pop(L, 1);
    return o;
}

bool isNonPortSubdir(const std::string& name) {
    return name == "examples" || name == "patches" || name == "docs" ||
           name == "tests" || name == "files" || name == "assets";
}

struct ScannedPort {
    std::string id;
    std::string dir;
    std::string root;
    bool hasBuild = false;
    bool hasFeatures = false;
    bool hasPlugin = false;
    bool hasUse = false;
    bool hasRun = false;
    bool hasProvides = false;
    std::string portField;
    std::string versionField;
    std::string descField;
    std::string featuresText;
};

std::string trimYamlScalar(const std::string& raw) {
    std::size_t s = 0;
    while (s < raw.size() && (raw[s] == ' ' || raw[s] == '\t' || raw[s] == '\r')) ++s;
    std::size_t e = raw.size();
    while (e > s && (raw[e - 1] == ' ' || raw[e - 1] == '\t' || raw[e - 1] == '\r')) --e;
    if (e <= s) return "";
    // Strip unquoted trailing inline comment (` #...`)
    if (raw[s] != '"' && raw[s] != '\'') {
        for (std::size_t i = s; i < e; ++i) {
            if (raw[i] == '#' && (i == s || raw[i - 1] == ' ' || raw[i - 1] == '\t')) {
                e = i;
                while (e > s && (raw[e - 1] == ' ' || raw[e - 1] == '\t')) --e;
                break;
            }
        }
    }
    if (e - s >= 2 && ((raw[s] == '"' && raw[e - 1] == '"') || (raw[s] == '\'' && raw[e - 1] == '\''))) {
        ++s;
        --e;
    }
    return raw.substr(s, e - s);
}

void extractQuickFeaturesMeta(const fs::path& featPath, ScannedPort& sp, bool includeFeaturesText = false) {
    std::ifstream ifs(featPath, std::ios::binary);
    if (!ifs) return;
    std::string content((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());
    std::size_t pos = 0;
    const std::size_t len = content.size();
    while (pos < len) {
        std::size_t nl = content.find('\n', pos);
        if (nl == std::string::npos) nl = len;
        if (nl > pos && content[pos] != ' ' && content[pos] != '\t' && content[pos] != '#') {
            std::size_t lineLen = nl - pos;
            if (lineLen > 5 && content.compare(pos, 5, "port:") == 0) {
                if (sp.portField.empty()) sp.portField = trimYamlScalar(content.substr(pos + 5, lineLen - 5));
            } else if (lineLen > 8 && content.compare(pos, 8, "version:") == 0) {
                if (sp.versionField.empty()) sp.versionField = trimYamlScalar(content.substr(pos + 8, lineLen - 8));
            } else if (lineLen > 12 && content.compare(pos, 12, "description:") == 0) {
                if (sp.descField.empty()) sp.descField = trimYamlScalar(content.substr(pos + 12, lineLen - 12));
            } else if (lineLen >= 9 && content.compare(pos, 9, "provides:") == 0) {
                std::string rest = trimYamlScalar(content.substr(pos + 9, lineLen - 9));
                if (rest != "[]") {
                    sp.hasProvides = true;
                }
            }
        }
        pos = nl + 1;
    }
    if (sp.hasProvides || includeFeaturesText) {
        sp.featuresText = std::move(content);
    }
}

void walkPortDir(const fs::path& dir, const std::string& rel, const std::string& rootStr,
                 std::vector<ScannedPort>& out, int depth = 0, int maxDepth = 16,
                 bool includeFeaturesText = false) {
    if (depth > maxDepth) return;  // guard against pathological nesting or symlink cycles
    std::error_code ec;
    bool hasBuild = false;
    bool hasFeat = false;
    bool hasPlug = false;
    bool hasUse = false;
    bool hasRun = false;
    std::vector<std::string> childNames;

    for (const auto& entry : fs::directory_iterator(dir, ec)) {
        if (ec) break;
        std::string name = filenameToUtf8(entry.path());
        if (name.empty()) continue;
        std::error_code dec;
        if (!rel.empty()) {
            if (name == "build.lua") {
                if (entry.is_regular_file(dec) && !dec) hasBuild = true;
                continue;
            }
            if (name == "features.yaml") {
                if (entry.is_regular_file(dec) && !dec) hasFeat = true;
                continue;
            }
            if (name == "plugin.lua") {
                if (entry.is_regular_file(dec) && !dec) hasPlug = true;
                continue;
            }
            if (name == "use.lua") {
                if (entry.is_regular_file(dec) && !dec) hasUse = true;
                continue;
            }
            if (name == "run.lua") {
                if (entry.is_regular_file(dec) && !dec) hasRun = true;
                continue;
            }
        }
        if (name[0] == '.' || name[0] == '_') continue;
        if (entry.is_symlink(dec) && !dec) continue;  // never follow dir symlinks into cycles
        if (!entry.is_directory(dec) || dec) continue;
        if (isNonPortSubdir(name)) {
            if (!fs::is_regular_file(entry.path() / "build.lua", dec) || dec) {
                continue;
            }
        }
        childNames.push_back(std::move(name));
    }

    if (!rel.empty() && (hasBuild || hasFeat)) {
        ScannedPort sp;
        sp.id = rel;
        sp.dir = pathToUtf8(dir);
        sp.root = rootStr;
        sp.hasBuild = hasBuild;
        sp.hasFeatures = hasFeat;
        sp.hasPlugin = hasPlug;
        sp.hasUse = hasUse;
        sp.hasRun = hasRun;
        if (hasFeat) {
            extractQuickFeaturesMeta(dir / "features.yaml", sp, includeFeaturesText);
        }
        out.push_back(std::move(sp));
    }

    if (depth >= maxDepth) return;
    std::sort(childNames.begin(), childNames.end());
    for (const auto& name : childNames) {
        std::string childRel = rel.empty() ? name : (rel + "/" + name);
        walkPortDir(dir / schedFsPath(name), childRel, rootStr, out, depth + 1, maxDepth, includeFeaturesText);
    }
}

}  // namespace

ScopedExecSlot::ScopedExecSlot() {
    std::unique_lock<std::mutex> lk(g_jobserverMu);
    if (g_jobserverMax <= 0) return;
    while (g_jobserverMax > 0 && g_jobserverActive >= g_jobserverMax && !isInterrupted()) {
        g_jobserverCv.wait_for(lk, std::chrono::milliseconds(100));
    }
    if (g_jobserverMax > 0 && !isInterrupted()) {
        g_jobserverActive++;
        acquired_ = true;
    }
}

void ScopedExecSlot::release() {
    if (!acquired_) return;
    {
        std::lock_guard<std::mutex> lk(g_jobserverMu);
        if (g_jobserverActive > 0) g_jobserverActive--;
        acquired_ = false;
    }
    g_jobserverCv.notify_one();
}

ScopedExecSlot::~ScopedExecSlot() {
    release();
}

// ---------------------------------------------------------------- parallel_exec

int l_parallel_exec(lua_State* L) {
    if (isFormalNoExecMode()) {
        std::fprintf(stderr,
            "FATAL [E_FORMAL_REAL_PROCESS_FORBIDDEN]: C++20 microkernel aborted real process API sys.parallel_exec() "
            "during formal verification! Port/plugin must short-circuit via ctx.sim/ctx.intent.\n");
        std::fflush(stderr);
        std::abort();
    }
    luaL_checktype(L, 1, LUA_TTABLE);
    lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, 1));
    int reqJobs = optFieldInt(L, 2, "jobs", 0);
    bool failFast = optFieldBool(L, 2, "fail_fast", false);

    char errBuf[256] = {0};
    bool hasErr = false;
    {
        std::vector<ExecOptions> tasks;
        tasks.reserve(static_cast<std::size_t>(n));
        for (lua_Integer i = 1; i <= n; ++i) {
            lua_rawgeti(L, 1, i);
            if (!lua_istable(L, -1)) {
                lua_pop(L, 1);
                std::snprintf(errBuf, sizeof(errBuf),
                              "parallel_exec: task #%d must be a table", static_cast<int>(i));
                hasErr = true;
                break;
            }
            tasks.push_back(parseExecTask(L, -1));
            lua_pop(L, 1);
        }

        if (!hasErr) {
            std::vector<ExecResult> results(tasks.size());
            std::vector<std::uint8_t> executed(tasks.size(), 0);
            if (!tasks.empty()) {
                int workers = defaultJobs(reqJobs, static_cast<int>(tasks.size()));
                std::atomic<std::size_t> nextIdx{0};
                std::atomic<bool> stop{false};

                auto workerFn = [&]() {
                    while (true) {
                        if (isInterrupted()) break;
                        if (failFast && stop.load(std::memory_order_acquire)) break;
                        // Peek before waiting for a jobserver slot so idle helper threads exit immediately.
                        if (nextIdx.load(std::memory_order_relaxed) >= tasks.size()) break;
                        ScopedExecSlot execSlot;
                        if (isInterrupted() || (failFast && stop.load(std::memory_order_acquire))) break;
                        std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
                        if (idx >= tasks.size()) break;
                        results[idx] = execute(tasks[idx]);
                        executed[idx] = 1;
                        if (failFast && results[idx].code != 0) {
                            stop.store(true, std::memory_order_release);
                        }
                    }
                };

                if (workers == 1) {
                    workerFn();
                } else {
                    std::vector<std::thread> threads;
                    threads.reserve(static_cast<std::size_t>(workers));
                    for (int w = 0; w < workers; ++w) {
                        threads.emplace_back(workerFn);
                    }
                    for (auto& t : threads) t.join();
                }
            }

            lua_createtable(L, static_cast<int>(results.size()), 0);
            for (std::size_t i = 0; i < results.size(); ++i) {
                lua_createtable(L, 0, 4);
                lua_pushinteger(L, executed[i] ? results[i].code : -1);
                lua_setfield(L, -2, "code");
                lua_pushlstring(L, results[i].out.data(), results[i].out.size());
                lua_setfield(L, -2, "out");
                lua_pushlstring(L, results[i].err.data(), results[i].err.size());
                lua_setfield(L, -2, "err");
                lua_pushboolean(L, executed[i] ? 1 : 0);
                lua_setfield(L, -2, "ran");
                lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
            }
        }
    }
    if (hasErr) {
        return luaL_error(L, "%s", errBuf);
    }
    return 1;
}

// ---------------------------------------------------------------- parallel_map (Multi-VM Lua)

int l_parallel_map(lua_State* L) {
    RuntimeConfig* cfg = runtimeConfigOf(L);
    luaL_checktype(L, 1, LUA_TTABLE);
    std::string modName = luaL_checkstring(L, 2);
    std::string fnName = luaL_checkstring(L, 3);

    int reqJobs = optFieldInt(L, 4, "jobs", 0);
    bool failFast = optFieldBool(L, 4, "fail_fast", false);
    std::string initMod = optFieldStr(L, 4, "init_module");
    std::string initFn = optFieldStr(L, 4, "init_fn");
    LuaValue sharedCtx = LuaValue::nil();
    if (lua_istable(L, 4)) {
        lua_getfield(L, 4, "shared");
        sharedCtx = LuaValue::fromLua(L, -1);
        lua_pop(L, 1);
    }

    lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, 1));
    std::vector<LuaValue> items;
    items.reserve(static_cast<std::size_t>(n));
    for (lua_Integer i = 1; i <= n; ++i) {
        lua_rawgeti(L, 1, i);
        items.push_back(LuaValue::fromLua(L, -1));
        lua_pop(L, 1);
    }

    struct MapOut {
        bool ok = false;
        bool skipped = false;
        LuaValue value;
        std::string err;
    };
    std::vector<MapOut> results(items.size());

    if (!items.empty()) {
        int workers = defaultJobs(reqJobs, static_cast<int>(items.size()));
        std::atomic<std::size_t> nextIdx{0};
        std::atomic<bool> stop{false};

        auto workerFn = [&]() {
            lua_State* WL = createSandboxedState(cfg, /*isWorker=*/true);
            if (!WL) {
                while (true) {
                    std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
                    if (idx >= items.size()) break;
                    results[idx].ok = false;
                    results[idx].err = "failed to create worker Lua state";
                }
                return;
            }
            if (!initMod.empty() && !initFn.empty()) {
                sharedCtx.pushToLua(WL);
                if (!callSandboxedModuleFn(WL, initMod, initFn, 1)) {
                    std::string initErr = lua_tostring(WL, -1) ? lua_tostring(WL, -1) : "worker init failed";
                    lua_pop(WL, 1);
                    lua_close(WL);
                    while (true) {
                        std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
                        if (idx >= items.size()) break;
                        results[idx].ok = false;
                        results[idx].err = initErr;
                    }
                    return;
                }
                lua_pop(WL, 1);
            }
            while (true) {
                std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
                if (idx >= items.size()) break;
                if (isInterrupted()) {
                    results[idx].ok = false;
                    results[idx].skipped = true;
                    results[idx].err = "interrupted by signal";
                    continue;
                }
                if (failFast && stop.load(std::memory_order_acquire)) {
                    results[idx].ok = false;
                    results[idx].skipped = true;
                    results[idx].err = "aborted (fail_fast)";
                    continue;
                }
                int topBefore = lua_gettop(WL);
                try {
                    items[idx].pushToLua(WL);
                    sharedCtx.pushToLua(WL);
                    if (callSandboxedModuleFn(WL, modName, fnName, 2)) {
                        results[idx].ok = true;
                        results[idx].value = LuaValue::fromLua(WL, -1);
                    } else {
                        results[idx].ok = false;
                        const char* em = lua_tostring(WL, -1);
                        results[idx].err = em ? em : "worker Lua error";
                        if (failFast) stop.store(true, std::memory_order_release);
                    }
                } catch (const std::exception& ex) {
                    results[idx].ok = false;
                    results[idx].err = std::string("worker C++ exception: ") + ex.what();
                    if (failFast) stop.store(true, std::memory_order_release);
                } catch (...) {
                    results[idx].ok = false;
                    results[idx].err = "worker unknown C++ exception";
                    if (failFast) stop.store(true, std::memory_order_release);
                }
                lua_settop(WL, topBefore);
            }
            lua_close(WL);
        };

        if (workers == 1) {
            workerFn();
        } else {
            std::vector<std::thread> threads;
            threads.reserve(static_cast<std::size_t>(workers));
            for (int w = 0; w < workers; ++w) threads.emplace_back(workerFn);
            for (auto& t : threads) t.join();
        }
    }

    lua_createtable(L, static_cast<int>(results.size()), 0);
    for (std::size_t i = 0; i < results.size(); ++i) {
        lua_createtable(L, 0, 3);
        lua_pushboolean(L, results[i].ok ? 1 : 0);
        lua_setfield(L, -2, "ok");
        if (results[i].skipped) {
            lua_pushboolean(L, 1);
            lua_setfield(L, -2, "skipped");
        }
        if (results[i].ok) {
            results[i].value.pushToLua(L);
            lua_setfield(L, -2, "value");
        } else {
            lua_pushlstring(L, results[i].err.data(), results[i].err.size());
            lua_setfield(L, -2, "err");
        }
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

// ---------------------------------------------------------------- parallel_dag (Topological Multi-VM Scheduler)

int l_parallel_dag(lua_State* L) {
    RuntimeConfig* cfg = runtimeConfigOf(L);
    luaL_checktype(L, 1, LUA_TTABLE);
    const char* modCStr = luaL_checkstring(L, 2);
    const char* fnCStr = luaL_checkstring(L, 3);

    char errBuf[256] = {0};
    bool hasErr = false;
    {
        std::string modName(modCStr);
        std::string fnName(fnCStr);

        int reqJobs = optFieldInt(L, 4, "jobs", 0);
        bool failFast = optFieldBool(L, 4, "fail_fast", true);
        bool strictDeps = optFieldBool(L, 4, "strict_deps", false);
        std::string initMod = optFieldStr(L, 4, "init_module");
        std::string initFn = optFieldStr(L, 4, "init_fn");
        LuaValue sharedCtx = LuaValue::nil();
        if (lua_istable(L, 4)) {
            lua_getfield(L, 4, "shared");
            sharedCtx = LuaValue::fromLua(L, -1);
            lua_pop(L, 1);
        }

        struct DagNode {
            std::string id;
            std::vector<std::string> deps;
            LuaValue payload;
            int inDegree = 0;
            std::vector<std::size_t> dependents;
            bool ok = false;
            bool skipped = false;
            bool done = false;
            LuaValue result;
            std::string err;
        };

        lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, 1));
        std::vector<DagNode> nodes;
        nodes.reserve(static_cast<std::size_t>(n));
        std::unordered_map<std::string, std::size_t> idToIdx;
        for (lua_Integer i = 1; i <= n; ++i) {
            lua_rawgeti(L, 1, i);
            if (!lua_istable(L, -1)) {
                lua_pop(L, 1);
                std::snprintf(errBuf, sizeof(errBuf),
                              "parallel_dag: node #%d must be a table", static_cast<int>(i));
                hasErr = true;
                break;
            }
            DagNode node;
            node.id = optFieldStr(L, -1, "id");
            if (node.id.empty()) {
                lua_pop(L, 1);
                std::snprintf(errBuf, sizeof(errBuf),
                              "parallel_dag: node #%d missing id", static_cast<int>(i));
                hasErr = true;
                break;
            }
            if (idToIdx.find(node.id) != idToIdx.end()) {
                lua_pop(L, 1);
                std::snprintf(errBuf, sizeof(errBuf),
                              "parallel_dag: duplicate node id '%s'", node.id.c_str());
                hasErr = true;
                break;
            }
            lua_getfield(L, -1, "deps");
            if (lua_istable(L, -1)) {
                lua_Integer dn = static_cast<lua_Integer>(lua_rawlen(L, -1));
                for (lua_Integer j = 1; j <= dn; ++j) {
                    lua_rawgeti(L, -1, j);
                    if (lua_isstring(L, -1)) node.deps.emplace_back(lua_tostring(L, -1));
                    lua_pop(L, 1);
                }
            }
            lua_pop(L, 1);
            lua_getfield(L, -1, "payload");
            node.payload = LuaValue::fromLua(L, -1);
            lua_pop(L, 1);

            idToIdx[node.id] = nodes.size();
            nodes.push_back(std::move(node));
            lua_pop(L, 1);
        }

        if (!hasErr) {
            // Build adjacency + in-degrees (reject explicit self-loops immediately).
            for (std::size_t i = 0; i < nodes.size() && !hasErr; ++i) {
                std::unordered_set<std::size_t> uniqDeps;
                for (const auto& depId : nodes[i].deps) {
                    auto it = idToIdx.find(depId);
                    if (it == idToIdx.end()) {
                        if (strictDeps) {
                            std::snprintf(errBuf, sizeof(errBuf),
                                          "parallel_dag: node '%s' depends on unknown node '%s'",
                                          nodes[i].id.c_str(), depId.c_str());
                            hasErr = true;
                            break;
                        }
                        continue;
                    }
                    if (it->second == i) {
                        std::snprintf(errBuf, sizeof(errBuf),
                                      "parallel_dag: self-dependency cycle on node '%s'",
                                      nodes[i].id.c_str());
                        hasErr = true;
                        break;
                    }
                    if (uniqDeps.insert(it->second).second) {
                        nodes[it->second].dependents.push_back(i);
                        nodes[i].inDegree++;
                    }
                }
            }

            // Quick Kahn cycle check before launching threads.
            std::vector<int> deg(nodes.size());
            std::queue<std::size_t> q;
            for (std::size_t i = 0; i < nodes.size(); ++i) {
                deg[i] = nodes[i].inDegree;
                if (deg[i] == 0) q.push(i);
            }
            std::size_t visited = 0;
            while (!q.empty()) {
                std::size_t u = q.front();
                q.pop();
                visited++;
                for (std::size_t v : nodes[u].dependents) {
                    if (--deg[v] == 0) q.push(v);
                }
            }
            if (visited != nodes.size()) {
                std::snprintf(errBuf, sizeof(errBuf), "parallel_dag: dependency cycle detected");
                hasErr = true;
            }
        }

        if (!hasErr) {
            std::vector<std::string> completionOrder;
            completionOrder.reserve(nodes.size());
            bool allOk = true;

            if (!nodes.empty()) {
                int workers = defaultJobs(reqJobs, static_cast<int>(nodes.size()));
                int totalBudget = reqJobs > 0 ? reqJobs : static_cast<int>(std::thread::hardware_concurrency());
                if (totalBudget < 1) totalBudget = 1;
                JobserverScope jobScope(totalBudget);

                std::mutex mu;
                std::condition_variable cv;
                std::queue<std::size_t> ready;
                std::size_t remaining = nodes.size();
                int activeWorkers = 0;
                bool aborted = false;

                for (std::size_t i = 0; i < nodes.size(); ++i) {
                    if (nodes[i].inDegree == 0) ready.push(i);
                }

                auto markSkippedRecursive = [&](auto&& self, std::size_t idx, const std::string& reason) -> void {
                    if (nodes[idx].done) return;
                    nodes[idx].done = true;
                    nodes[idx].ok = false;
                    nodes[idx].skipped = true;
                    nodes[idx].err = reason;
                    remaining--;
                    for (std::size_t depOf : nodes[idx].dependents) {
                        self(self, depOf, "dependency failed: " + nodes[idx].id);
                    }
                };

                auto workerFn = [&]() {
                    lua_State* WL = createSandboxedState(cfg, /*isWorker=*/true);
                    bool initOk = (WL != nullptr);
                    std::string initErr;
                    if (initOk && !initMod.empty() && !initFn.empty()) {
                        sharedCtx.pushToLua(WL);
                        if (!callSandboxedModuleFn(WL, initMod, initFn, 1)) {
                            initOk = false;
                            const char* em = lua_tostring(WL, -1);
                            initErr = em ? em : "worker init failed";
                        }
                        lua_pop(WL, 1);
                    }

                    while (true) {
                        std::size_t idx = 0;
                        int subJobs = 1;
                        {
                            std::unique_lock<std::mutex> lock(mu);
                            cv.wait(lock, [&]() {
                                return !ready.empty() || remaining == 0 || (aborted && activeWorkers == 0);
                            });
                            if (ready.empty()) {
                                if (remaining == 0 || aborted) break;
                                continue;
                            }
                            idx = ready.front();
                            ready.pop();
                            if (nodes[idx].done) continue;
                            if (aborted || isInterrupted()) {
                                aborted = true;
                                markSkippedRecursive(markSkippedRecursive, idx,
                                    isInterrupted() ? "interrupted by signal" : "aborted (fail_fast)");
                                cv.notify_all();
                                continue;
                            }
                            activeWorkers++;
                            // Dynamic C++ jobserver (`JobserverScope` + `ScopedExecSlot`) enforces `totalBudget`
                            // globally across all workers, so every multi-file atom gets the full `totalBudget`
                            // ceiling and bursts across idle cores the instant sibling atoms complete!
                            subJobs = totalBudget;
                        }

                        bool nodeOk = false;
                        LuaValue nodeResult = LuaValue::nil();
                        std::string nodeErr;

                        if (!initOk) {
                            nodeOk = false;
                            nodeErr = initErr.empty() ? "failed to create worker Lua state" : initErr;
                        } else {
                            int topBefore = lua_gettop(WL);
                            // Build task table { id = ..., payload = ..., worker_jobs = ... }
                            lua_createtable(WL, 0, 3);
                            lua_pushlstring(WL, nodes[idx].id.data(), nodes[idx].id.size());
                            lua_setfield(WL, -2, "id");
                            nodes[idx].payload.pushToLua(WL);
                            lua_setfield(WL, -2, "payload");
                            lua_pushinteger(WL, subJobs);
                            lua_setfield(WL, -2, "worker_jobs");

                            sharedCtx.pushToLua(WL);
                            if (callSandboxedModuleFn(WL, modName, fnName, 2)) {
                                nodeOk = true;
                                nodeResult = LuaValue::fromLua(WL, -1);
                            } else {
                                nodeOk = false;
                                const char* em = lua_tostring(WL, -1);
                                nodeErr = em ? em : "worker Lua error";
                            }
                            lua_settop(WL, topBefore);
                        }

                        {
                            std::lock_guard<std::mutex> lock(mu);
                            activeWorkers--;
                            nodes[idx].done = true;
                            nodes[idx].ok = nodeOk;
                            nodes[idx].result = std::move(nodeResult);
                            nodes[idx].err = std::move(nodeErr);
                            remaining--;
                            completionOrder.push_back(nodes[idx].id);
                            if (nodeOk) {
                                for (std::size_t depOf : nodes[idx].dependents) {
                                    if (!nodes[depOf].done) {
                                        nodes[depOf].inDegree--;
                                        if (nodes[depOf].inDegree == 0) {
                                            ready.push(depOf);
                                        }
                                    }
                                }
                            } else {
                                allOk = false;
                                if (failFast) aborted = true;
                                for (std::size_t depOf : nodes[idx].dependents) {
                                    markSkippedRecursive(markSkippedRecursive, depOf,
                                                         "dependency failed: " + nodes[idx].id);
                                }
                            }
                            cv.notify_all();
                        }
                    }
                    if (WL) lua_close(WL);
                };

                if (workers == 1) {
                    workerFn();
                } else {
                    std::vector<std::thread> threads;
                    threads.reserve(static_cast<std::size_t>(workers));
                    for (int w = 0; w < workers; ++w) threads.emplace_back(workerFn);
                    for (auto& t : threads) t.join();
                }

                // Mark any unreached nodes (blocked on aborted branches under fail_fast) cleanly as skipped.
                for (auto& node : nodes) {
                    if (!node.done) {
                        node.done = true;
                        node.ok = false;
                        node.skipped = true;
                        if (node.err.empty()) {
                            node.err = "aborted (fail_fast)";
                        }
                    }
                }
            }

            lua_createtable(L, 0, 3);
            lua_pushboolean(L, allOk ? 1 : 0);
            lua_setfield(L, -2, "ok");

            lua_createtable(L, 0, static_cast<int>(nodes.size()));
            for (const auto& node : nodes) {
                lua_createtable(L, 0, 4);
                lua_pushboolean(L, node.ok ? 1 : 0);
                lua_setfield(L, -2, "ok");
                lua_pushboolean(L, node.skipped ? 1 : 0);
                lua_setfield(L, -2, "skipped");
                if (node.ok) {
                    node.result.pushToLua(L);
                    lua_setfield(L, -2, "value");
                } else if (!node.err.empty()) {
                    lua_pushlstring(L, node.err.data(), node.err.size());
                    lua_setfield(L, -2, "err");
                }
                lua_setfield(L, -2, node.id.c_str());
            }
            lua_setfield(L, -2, "results");

            lua_createtable(L, static_cast<int>(completionOrder.size()), 0);
            for (std::size_t i = 0; i < completionOrder.size(); ++i) {
                lua_pushlstring(L, completionOrder[i].data(), completionOrder[i].size());
                lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
            }
            lua_setfield(L, -2, "order");
        }
    }
    if (hasErr) {
        return luaL_error(L, "%s", errBuf);
    }
    return 1;
}

// ---------------------------------------------------------------- scan_ports (Multi-threaded C++ port discovery)

int l_scan_ports(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    lua_Integer nRoots = static_cast<lua_Integer>(lua_rawlen(L, 1));
    int reqJobs = optFieldInt(L, 2, "jobs", 0);
    int maxDepth = optFieldInt(L, 2, "max_depth", 16);
    bool includeFeaturesText = optFieldBool(L, 2, "include_features_text", false);
    if (maxDepth < 1) maxDepth = 1;
    if (maxDepth > 16) maxDepth = 16;

    std::vector<std::string> roots;
    roots.reserve(static_cast<std::size_t>(nRoots));
    for (lua_Integer i = 1; i <= nRoots; ++i) {
        lua_rawgeti(L, 1, i);
        if (lua_isstring(L, -1)) roots.emplace_back(lua_tostring(L, -1));
        lua_pop(L, 1);
    }

    struct TopItem {
        std::size_t rootIdx;
        std::string rootStr;
        fs::path path;
        std::string name;
    };
    std::vector<TopItem> topItems;
    for (std::size_t r = 0; r < roots.size(); ++r) {
        std::error_code ec;
        fs::path rootPath = schedFsPath(roots[r]);
        if (!fs::is_directory(rootPath, ec) || ec) continue;
        std::string rootNorm = pathToUtf8(rootPath);
        std::vector<std::string> names;
        for (const auto& entry : fs::directory_iterator(rootPath, ec)) {
            if (ec) break;
            std::string name = filenameToUtf8(entry.path());
            if (name.empty() || name[0] == '.' || name[0] == '_') continue;
            std::error_code dec;
            if (entry.is_symlink(dec) && !dec) continue;
            if (!entry.is_directory(dec) || dec) continue;
            if (isNonPortSubdir(name)) {
                if (!fs::is_regular_file(entry.path() / "build.lua", dec) || dec) {
                    continue;
                }
            }
            names.push_back(std::move(name));
        }
        std::sort(names.begin(), names.end());
        for (auto& name : names) {
            topItems.push_back(TopItem{r, rootNorm, rootPath / schedFsPath(name), std::move(name)});
        }
    }

    std::vector<std::vector<ScannedPort>> perItem(topItems.size());
    if (!topItems.empty()) {
        int workers = defaultJobs(reqJobs, static_cast<int>(topItems.size()));
        if (reqJobs <= 0 && workers < 24) {
            workers = std::min(24, static_cast<int>(topItems.size()));
        }
        std::atomic<std::size_t> nextIdx{0};
        auto workerFn = [&]() {
            while (true) {
                std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
                if (idx >= topItems.size()) break;
                walkPortDir(topItems[idx].path, topItems[idx].name, topItems[idx].rootStr, perItem[idx], 1, maxDepth, includeFeaturesText);
            }
        };
        if (workers == 1) {
            workerFn();
        } else {
            std::vector<std::thread> threads;
            threads.reserve(static_cast<std::size_t>(workers));
            for (int w = 0; w < workers; ++w) threads.emplace_back(workerFn);
            for (auto& t : threads) t.join();
        }
    }

    // Merge preserving (root, id) uniqueness and first-root-wins order when caller wants flat list.
    std::vector<ScannedPort> flat;
    flat.reserve(2048);
    for (auto& bucket : perItem) {
        for (auto& p : bucket) {
            flat.push_back(std::move(p));
        }
    }

    lua_createtable(L, static_cast<int>(flat.size()), 0);
    for (std::size_t i = 0; i < flat.size(); ++i) {
        lua_createtable(L, 0, 13);
        lua_pushlstring(L, flat[i].id.data(), flat[i].id.size());
        lua_setfield(L, -2, "id");
        lua_pushlstring(L, flat[i].dir.data(), flat[i].dir.size());
        lua_setfield(L, -2, "dir");
        lua_pushlstring(L, flat[i].root.data(), flat[i].root.size());
        lua_setfield(L, -2, "root");
        lua_pushboolean(L, flat[i].hasBuild ? 1 : 0);
        lua_setfield(L, -2, "has_build");
        lua_pushboolean(L, flat[i].hasFeatures ? 1 : 0);
        lua_setfield(L, -2, "has_features");
        lua_pushboolean(L, flat[i].hasPlugin ? 1 : 0);
        lua_setfield(L, -2, "has_plugin");
        lua_pushboolean(L, flat[i].hasUse ? 1 : 0);
        lua_setfield(L, -2, "has_use");
        lua_pushboolean(L, flat[i].hasRun ? 1 : 0);
        lua_setfield(L, -2, "has_run");
        lua_pushboolean(L, flat[i].hasProvides ? 1 : 0);
        lua_setfield(L, -2, "has_provides");
        if (!flat[i].portField.empty()) {
            lua_pushlstring(L, flat[i].portField.data(), flat[i].portField.size());
            lua_setfield(L, -2, "port_field");
        }
        if (!flat[i].versionField.empty()) {
            lua_pushlstring(L, flat[i].versionField.data(), flat[i].versionField.size());
            lua_setfield(L, -2, "version_field");
        }
        if (!flat[i].descField.empty()) {
            lua_pushlstring(L, flat[i].descField.data(), flat[i].descField.size());
            lua_setfield(L, -2, "description_field");
        }
        if (!flat[i].featuresText.empty()) {
            lua_pushlstring(L, flat[i].featuresText.data(), flat[i].featuresText.size());
            lua_setfield(L, -2, "features_text");
        }
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

}  // namespace gcpkg
