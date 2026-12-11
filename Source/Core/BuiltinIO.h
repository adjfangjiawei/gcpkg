#pragma once

#include <lua.hpp>

namespace gcpkg {

// Builtin in-process bootstrap primitives compiled directly into the gcpkg binary
// so first-time bootstrap never relies on host OS `tar`, `unzip`, `curl`, or `sha256sum`.
int l_builtin_extract(lua_State* L);
int l_builtin_download(lua_State* L);
int l_builtin_sha256(lua_State* L);
int l_builtin_capabilities(lua_State* L);

}  // namespace gcpkg
