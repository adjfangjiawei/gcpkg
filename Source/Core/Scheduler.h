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
    std::atomic<bool> trace{false};
    std::atomic<int> traceIntervalMs{1000};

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

// Creates a fully initialized Lua 5.4 state sharing `cfg`.
// `isWorker == true` sets `_G.GCPKG_WORKER_VM = true` inside the VM environment.
lua_State* createSandboxedState(RuntimeConfig* cfg, bool isWorker = false);

// Invokes `require(moduleName)[fnName](...)` inside a microkernel VM.
bool callSandboxedModuleFn(lua_State* L, const std::string& moduleName,
                           const std::string& fnName, int nargs);

// Generic concurrency & high-speed native C++ primitives registered on `gcpkg.sys`.
// Strictly domain-agnostic (zero HTTP/archive/business concurrency primitives).
int l_parallel_exec(lua_State* L);
int l_parallel_map(lua_State* L);
int l_parallel_dag(lua_State* L);
int l_scan_ports(lua_State* L);

// Process-wide dynamic jobserver slot guard active during `parallel_dag`.
// Acquires one subprocess execution slot (if a DAG budget is active) and releases it on destruction.
// Guarantees total concurrent OS subprocesses <= budget while allowing multi-file atoms
// (`parallel_exec`) to dynamically burst across all free CPU cores when sibling atoms finish.
class ScopedExecSlot {
public:
    ScopedExecSlot();
    ~ScopedExecSlot();
    ScopedExecSlot(const ScopedExecSlot&) = delete;
    ScopedExecSlot& operator=(const ScopedExecSlot&) = delete;
    void release();
private:
    bool acquired_ = false;
};

}  // namespace gcpkg
