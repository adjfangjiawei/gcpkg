#include "Scheduler.h"

#include "BuiltinIO.h"
#include "LuaValue.h"
#include "Process.h"

#include <algorithm>
#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <mutex>
#include <queue>
#include <string>
#include <thread>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace fs = std::filesystem;

namespace gcpkg {

namespace {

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

ExecOptions parseExecTask(lua_State* L, int idx) {
    idx = lua_absindex(L, idx);
    ExecOptions o;
    o.capture = optFieldBool(L, idx, "capture", false);
    o.quiet = optFieldBool(L, idx, "quiet", false);
    o.cwd = optFieldStr(L, idx, "cwd");
    o.log = optFieldStr(L, idx, "log");

    lua_getfield(L, idx, "cmd");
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
    return o;
}

bool isNonPortSubdir(const std::string& name) {
    return name == "examples" || name == "patches" || name == "docs" ||
           name == "tests" || name == "files" || name == "assets";
}

struct ScannedPort {
    std::string id;
    std::string dir;
    bool hasFeatures = false;
    bool hasPlugin = false;
};

void walkPortDir(const fs::path& dir, const std::string& rel,
                 std::vector<ScannedPort>& out) {
    std::error_code ec;
    if (!rel.empty()) {
        fs::path buildLua = dir / "build.lua";
        if (fs::is_regular_file(buildLua, ec) && !ec) {
            bool hasFeat = fs::is_regular_file(dir / "features.yaml", ec) && !ec;
            bool hasPlug = fs::is_regular_file(dir / "plugin.lua", ec) && !ec;
            out.push_back(ScannedPort{rel, dir.string(), hasFeat, hasPlug});
        }
    }
    std::vector<std::string> childNames;
    for (const auto& entry : fs::directory_iterator(dir, ec)) {
        if (ec) break;
        std::string name = entry.path().filename().string();
        if (name.empty() || name[0] == '.' || name[0] == '_') continue;
        std::error_code dec;
        if (!entry.is_directory(dec) || dec) continue;
        if (isNonPortSubdir(name)) {
            if (!fs::is_regular_file(entry.path() / "build.lua", dec) || dec) {
                continue;
            }
        }
        childNames.push_back(std::move(name));
    }
    std::sort(childNames.begin(), childNames.end());
    for (const auto& name : childNames) {
        std::string childRel = rel.empty() ? name : (rel + "/" + name);
        walkPortDir(dir / name, childRel, out);
    }
}

}  // namespace

// ---------------------------------------------------------------- parallel_exec

int l_parallel_exec(lua_State* L) {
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
                        if (failFast && stop.load(std::memory_order_acquire)) break;
                        std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
                        if (idx >= tasks.size()) break;
                        if (failFast && stop.load(std::memory_order_acquire)) break;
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
                lua_createtable(L, 0, 3);
                lua_pushinteger(L, executed[i] ? results[i].code : -1);
                lua_setfield(L, -2, "code");
                lua_pushlstring(L, results[i].out.data(), results[i].out.size());
                lua_setfield(L, -2, "out");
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

// ---------------------------------------------------------------- parallel_download

int l_parallel_download(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, 1));
    int reqJobs = optFieldInt(L, 2, "jobs", 8);

    char errBuf[256] = {0};
    bool hasErr = false;
    {
        struct DlTask {
            std::string url;
            std::string dest;
            DownloadOptions opts;
        };
        std::vector<DlTask> tasks;
        tasks.reserve(static_cast<std::size_t>(n));
        for (lua_Integer i = 1; i <= n; ++i) {
            lua_rawgeti(L, 1, i);
            if (!lua_istable(L, -1)) {
                lua_pop(L, 1);
                std::snprintf(errBuf, sizeof(errBuf),
                              "parallel_download: task #%d must be a table", static_cast<int>(i));
                hasErr = true;
                break;
            }
            DlTask t;
            t.url = optFieldStr(L, -1, "url");
            t.dest = optFieldStr(L, -1, "dest");
            t.opts.proxy = optFieldStr(L, -1, "proxy");
            t.opts.noproxy = optFieldStr(L, -1, "noproxy");
            t.opts.connectTimeout = optFieldInt(L, -1, "connect_timeout", 20);
            t.opts.retries = optFieldInt(L, -1, "retries", 5);
            t.opts.expectedSha256 = optFieldStr(L, -1, "sha256");
            tasks.push_back(std::move(t));
            lua_pop(L, 1);
        }

        if (!hasErr) {
            std::vector<DownloadResult> results(tasks.size());
            if (!tasks.empty()) {
                int workers = defaultJobs(reqJobs, static_cast<int>(tasks.size()));
                std::atomic<std::size_t> nextIdx{0};

                auto workerFn = [&]() {
                    while (true) {
                        std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
                        if (idx >= tasks.size()) break;
                        results[idx] = downloadFile(tasks[idx].url, tasks[idx].dest, tasks[idx].opts);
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

            lua_createtable(L, static_cast<int>(results.size()), 0);
            for (std::size_t i = 0; i < results.size(); ++i) {
                lua_createtable(L, 0, 4);
                lua_pushboolean(L, results[i].ok ? 1 : 0);
                lua_setfield(L, -2, "ok");
                lua_pushinteger(L, results[i].httpCode);
                lua_setfield(L, -2, "code");
                if (!results[i].error.empty()) {
                    lua_pushlstring(L, results[i].error.data(), results[i].error.size());
                    lua_setfield(L, -2, "err");
                }
                if (!results[i].sha256.empty()) {
                    lua_pushlstring(L, results[i].sha256.data(), results[i].sha256.size());
                    lua_setfield(L, -2, "sha256");
                }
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
        LuaValue value;
        std::string err;
    };
    std::vector<MapOut> results(items.size());

    if (!items.empty()) {
        int workers = defaultJobs(reqJobs, static_cast<int>(items.size()));
        std::atomic<std::size_t> nextIdx{0};

        auto workerFn = [&]() {
            lua_State* WL = createSandboxedState(cfg);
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
                int topBefore = lua_gettop(WL);
                items[idx].pushToLua(WL);
                sharedCtx.pushToLua(WL);
                if (callSandboxedModuleFn(WL, modName, fnName, 2)) {
                    results[idx].ok = true;
                    results[idx].value = LuaValue::fromLua(WL, -1);
                } else {
                    results[idx].ok = false;
                    const char* em = lua_tostring(WL, -1);
                    results[idx].err = em ? em : "worker Lua error";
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
        lua_createtable(L, 0, 2);
        lua_pushboolean(L, results[i].ok ? 1 : 0);
        lua_setfield(L, -2, "ok");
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
            // Build adjacency + in-degrees.
            for (std::size_t i = 0; i < nodes.size(); ++i) {
                std::unordered_set<std::size_t> uniqDeps;
                for (const auto& depId : nodes[i].deps) {
                    auto it = idToIdx.find(depId);
                    if (it != idToIdx.end() && it->second != i && uniqDeps.insert(it->second).second) {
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
                    lua_State* WL = createSandboxedState(cfg);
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
                            if (aborted) {
                                markSkippedRecursive(markSkippedRecursive, idx, "aborted (fail_fast)");
                                cv.notify_all();
                                continue;
                            }
                            activeWorkers++;
                            int concurrent = std::max(1, activeWorkers + static_cast<int>(ready.size()));
                            subJobs = std::max(1, totalBudget / std::min(workers, concurrent));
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

    std::vector<std::string> roots;
    roots.reserve(static_cast<std::size_t>(nRoots));
    for (lua_Integer i = 1; i <= nRoots; ++i) {
        lua_rawgeti(L, 1, i);
        if (lua_isstring(L, -1)) roots.emplace_back(lua_tostring(L, -1));
        lua_pop(L, 1);
    }

    struct TopItem {
        std::size_t rootIdx;
        fs::path path;
        std::string name;
    };
    std::vector<TopItem> topItems;
    for (std::size_t r = 0; r < roots.size(); ++r) {
        std::error_code ec;
        if (!fs::is_directory(roots[r], ec) || ec) continue;
        std::vector<std::string> names;
        for (const auto& entry : fs::directory_iterator(roots[r], ec)) {
            if (ec) break;
            std::string name = entry.path().filename().string();
            if (name.empty() || name[0] == '.' || name[0] == '_') continue;
            std::error_code dec;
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
            topItems.push_back(TopItem{r, fs::path(roots[r]) / name, std::move(name)});
        }
    }

    std::vector<std::vector<ScannedPort>> perItem(topItems.size());
    if (!topItems.empty()) {
        int workers = defaultJobs(reqJobs, static_cast<int>(topItems.size()));
        // On WSL/9p or SSDs, scanning up to 16 top-level dirs concurrently hides stat() latency.
        if (reqJobs <= 0 && workers < 16) {
            workers = std::min(16, static_cast<int>(topItems.size()));
        }
        std::atomic<std::size_t> nextIdx{0};
        auto workerFn = [&]() {
            while (true) {
                std::size_t idx = nextIdx.fetch_add(1, std::memory_order_relaxed);
                if (idx >= topItems.size()) break;
                walkPortDir(topItems[idx].path, topItems[idx].name, perItem[idx]);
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

    // Merge preserving first-root-wins order.
    std::unordered_set<std::string> seen;
    std::vector<ScannedPort> flat;
    flat.reserve(2048);
    for (auto& bucket : perItem) {
        for (auto& p : bucket) {
            if (seen.insert(p.id).second) {
                flat.push_back(std::move(p));
            }
        }
    }

    lua_createtable(L, static_cast<int>(flat.size()), 0);
    for (std::size_t i = 0; i < flat.size(); ++i) {
        lua_createtable(L, 0, 4);
        lua_pushlstring(L, flat[i].id.data(), flat[i].id.size());
        lua_setfield(L, -2, "id");
        lua_pushlstring(L, flat[i].dir.data(), flat[i].dir.size());
        lua_setfield(L, -2, "dir");
        lua_pushboolean(L, flat[i].hasFeatures ? 1 : 0);
        lua_setfield(L, -2, "has_features");
        lua_pushboolean(L, flat[i].hasPlugin ? 1 : 0);
        lua_setfield(L, -2, "has_plugin");
        lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
    }
    return 1;
}

}  // namespace gcpkg
