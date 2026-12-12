#pragma once

#include <lua.hpp>

#include <atomic>
#include <mutex>
#include <shared_mutex>
#include <string>
#include <vector>

namespace gcpkg {

struct RuntimeConfig {
    std::string exe;
    std::string exeDir;
    std::string share;
    std::vector<std::string> args;
    std::atomic<bool> verbose{false};

    mutable std::shared_mutex rootsMutex;
    std::vector<std::string> roots;

    std::vector<std::string> snapshotRoots() const {
        std::shared_lock<std::shared_mutex> lock(rootsMutex);
        return roots;
    }

    void prependRoot(const std::string& p) {
        std::unique_lock<std::shared_mutex> lock(rootsMutex);
        for (const auto& existing : roots) {
            if (existing == p) return;
        }
        roots.insert(roots.begin(), p);
    }
};

// Creates a fully initialized sandboxed Lua 5.4 state sharing `cfg`.
// Used both for the main VM and for every concurrent worker VM.
lua_State* createSandboxedState(RuntimeConfig* cfg);

// Invokes `require(moduleName)[fnName](...)` inside a sandboxed VM.
// Returns true on success (result left on top of stack), false on error
// (error message left on top of stack).
bool callSandboxedModuleFn(lua_State* L, const std::string& moduleName,
                           const std::string& fnName, int nargs);

// Concurrency & high-speed native C++ primitives registered on `gcpkg.sys`.
int l_parallel_exec(lua_State* L);
int l_parallel_download(lua_State* L);
int l_parallel_map(lua_State* L);
int l_parallel_dag(lua_State* L);
int l_scan_ports(lua_State* L);

}  // namespace gcpkg
