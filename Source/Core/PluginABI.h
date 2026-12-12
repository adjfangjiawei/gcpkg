#ifndef GCPKG_PLUGIN_ABI_H
#define GCPKG_PLUGIN_ABI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Stable C ABI for gcpkg compile-time and prebuilt native Lua plugins.
 *
 * Plugins using `abi_mode = "gcpkg_vtable"` NEVER link against liblua directly:
 * all Lua VM interactions go through the versioned `gcpkg_plugin_api_t` vtable
 * passed to the plugin's Lua-declared C entrypoint:
 *
 *   int my_plugin_entry(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L);
 *
 * This eliminates duplicate-liblua static state crashes and works uniformly
 * across ELF (.so), Mach-O (.dylib), and PE/COFF (.dll) hosts.
 */

#define GCPKG_PLUGIN_ABI_VERSION 1u

typedef struct lua_State gcpkg_lua_state;
typedef int (*gcpkg_lua_cfunction)(gcpkg_lua_state* L);

typedef struct gcpkg_plugin_api {
    uint32_t abi_version;
    uint32_t struct_size;
    int32_t lua_version_num;
    int32_t reserved;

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
} gcpkg_plugin_api_t;

typedef int (*gcpkg_plugin_vtable_entry_t)(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L);

#ifdef __cplusplus
}
#endif

#endif /* GCPKG_PLUGIN_ABI_H */
