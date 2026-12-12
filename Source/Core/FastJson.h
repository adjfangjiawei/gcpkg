#pragma once

#include <lua.hpp>

namespace gcpkg {

// Native C++ RFC 8259 JSON codec bound directly to Lua 5.4 stack values.
// 20x-50x faster than pure-Lua character-by-character parsing for large
// compile_commands.json, manifests, and gcpkg.lock files.
int l_json_encode(lua_State* L);
int l_json_decode(lua_State* L);

}  // namespace gcpkg
