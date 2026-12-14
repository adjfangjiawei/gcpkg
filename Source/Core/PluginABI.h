#ifndef GCPKG_PLUGIN_ABI_H
#define GCPKG_PLUGIN_ABI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Stable, strictly append-only C ABI for gcpkg native plugins.
 *
 * Versioning rules:
 *   - Major bumps ONLY on breaking layout changes.
 *   - Minor bumps strictly append new function pointers to the tail of
 *     `gcpkg_plugin_api_t` and increase `struct_size`.
 *   - A host with (major, minor) is compatible with any plugin built against
 *     (plugin_major == host_major && plugin_minor <= host_minor).
 *   - `gcpkg_vtable` plugins NEVER link against liblua directly and are
 *     decoupled from `lua_version_num`.
 *   - `gcpkg_rpc_v1` plugins are completely language-agnostic (zero Lua types)
 *     and run identically in-process, in isolated subprocesses, or remotely.
 */

#define GCPKG_PLUGIN_ABI_MAJOR 1u
#define GCPKG_PLUGIN_ABI_MINOR 2u
#define GCPKG_PLUGIN_ABI_VERSION GCPKG_PLUGIN_ABI_MAJOR

typedef struct lua_State gcpkg_lua_state;
typedef int (*gcpkg_lua_cfunction)(gcpkg_lua_state* L);

typedef struct gcpkg_plugin_api {
    /* --- v1.0 prefix (frozen layout, never reorder or remove) --- */
    uint32_t abi_version;      /* major version (1) */
    uint32_t struct_size;      /* sizeof(gcpkg_plugin_api_t) provided by host */
    int32_t lua_version_num;   /* informational only for vtable plugins */
    uint32_t abi_minor;        /* minor version (2) */

    int (*gettop)(gcpkg_lua_state* L);
    void (*settop)(gcpkg_lua_state* L, int idx);
    int (*type)(gcpkg_lua_state* L, int idx);

    void (*pushnil)(gcpkg_lua_state* L);
    void (*pushboolean)(gcpkg_lua_state* L, int b);
    void (*pushinteger)(gcpkg_lua_state* L, int64_t n);
    void (*pushnumber)(gcpkg_lua_state* L, double n);
    void (*pushlstring)(gcpkg_lua_state* L, const char* s, size_t len);
    void (*pushstring)(gcpkg_lua_state* L, const char* s);
    void (*pushcclosure)(gcpkg_lua_state* L, gcpkg_lua_cfunction fn, int n);

    void (*createtable)(gcpkg_lua_state* L, int narr, int nrec);
    void (*setfield)(gcpkg_lua_state* L, int idx, const char* k);
    void (*getfield)(gcpkg_lua_state* L, int idx, const char* k);
    void (*rawseti)(gcpkg_lua_state* L, int idx, int64_t n);
    void (*rawgeti)(gcpkg_lua_state* L, int idx, int64_t n);

    int (*toboolean)(gcpkg_lua_state* L, int idx);
    int64_t (*tointeger)(gcpkg_lua_state* L, int idx);
    double (*tonumber)(gcpkg_lua_state* L, int idx);
    const char* (*tolstring)(gcpkg_lua_state* L, int idx, size_t* len);
    const char* (*checklstring)(gcpkg_lua_state* L, int arg, size_t* len);
    int64_t (*checkinteger)(gcpkg_lua_state* L, int arg);
    double (*checknumber)(gcpkg_lua_state* L, int arg);

    int (*raise_error)(gcpkg_lua_state* L, const char* msg);

    /* --- v1.1 appended primitives (check abi_minor >= 1 or struct_size) --- */
    int (*is_interrupted)(void);
    void (*log)(const char* level, const char* msg);
    int (*pcall)(gcpkg_lua_state* L, int nargs, int nresults);
    int (*next)(gcpkg_lua_state* L, int idx);
    size_t (*rawlen)(gcpkg_lua_state* L, int idx);
    void* (*newuserdata)(gcpkg_lua_state* L, size_t size);
    void* (*touserdata)(gcpkg_lua_state* L, int idx);
    void (*pushlightuserdata)(gcpkg_lua_state* L, void* p);
    int (*newmetatable)(gcpkg_lua_state* L, const char* tname);
    void (*setmetatable)(gcpkg_lua_state* L, int idx);
    int (*upvalueindex)(int i);

    /* --- v1.2 appended primitives (check abi_minor >= 2 and struct_size) --- */
    void* host_ctx;            /* opaque host context pointer (may be NULL) */
} gcpkg_plugin_api_t;

typedef int (*gcpkg_plugin_vtable_entry_t)(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L);

/*
 * Language-agnostic binary-frame RPC ABI (`abi_mode = "gcpkg_rpc_v1"`).
 * Zero Lua dependency: usable from C, C++, Rust, Zig, Go, etc.
 * Runs identically in-process, inside isolated `subprocess` hosts, or remotely.
 */
typedef struct gcpkg_rpc_buf {
    const char* data;
    size_t len;
} gcpkg_rpc_buf_t;

typedef struct gcpkg_rpc_host {
    uint32_t rpc_version;      /* 1 */
    uint32_t struct_size;
    int (*is_interrupted)(void);
    void (*log)(const char* level, const char* msg);
    void* (*alloc)(size_t bytes);
    void (*free_mem)(void* ptr);
    /* --- v1.2 appended field (check struct_size before reading) --- */
    void* host_ctx;            /* opaque host context pointer (may be NULL) */
} gcpkg_rpc_host_t;

typedef struct gcpkg_rpc_response {
    int32_t status;            /* 0 = ok, non-zero = error */
    char* meta_json;           /* allocated via host->alloc (optional) */
    size_t meta_len;
    char* payload;             /* allocated via host->alloc (optional) */
    size_t payload_len;
} gcpkg_rpc_response_t;

typedef int (*gcpkg_rpc_invoke_fn)(
    const gcpkg_rpc_host_t* host,
    const char* method,
    gcpkg_rpc_buf_t meta_json,
    gcpkg_rpc_buf_t payload,
    gcpkg_rpc_response_t* out_resp);

/* Optional lifecycle hooks discovered automatically by host as `<symbol>_shutdown` and `<symbol>_health`
 * for BOTH `gcpkg_vtable` and `gcpkg_rpc_v1` plugins. */
typedef void (*gcpkg_plugin_shutdown_fn)(void);
typedef int (*gcpkg_plugin_health_fn)(void);
typedef gcpkg_plugin_shutdown_fn gcpkg_rpc_shutdown_fn;
typedef gcpkg_plugin_health_fn gcpkg_rpc_health_fn;

#ifdef __cplusplus
}
#endif

#endif /* GCPKG_PLUGIN_ABI_H */
