#pragma once

#include <cstddef>
#include <lua.hpp>

namespace gcpkg {

// Validate strict UTF-8 byte sequence (RFC 3629, rejects overlongs & surrogates).
bool isValidUtf8(const char* data, std::size_t len);

// Push or inspect the microkernel JSON/Canonical `null` sentinel & empty-array metatable.
void pushJsonNull(lua_State* L);
bool isJsonNull(lua_State* L, int idx);
void markAsArray(lua_State* L, int tableIdx);
bool isMarkedArray(lua_State* L, int tableIdx);

// Native C++ RFC 8259 JSON codec bound directly to Lua 5.4 stack values.
int l_json_encode(lua_State* L);
int l_json_decode(lua_State* L);
int l_json_empty_array(lua_State* L);

// Deterministic canonical_encode_v1 & H(domain, value) SHA-256 (§9.4 frozen vectors).
int l_canonical_encode_v1(lua_State* L);
int l_canonical_hash_v1(lua_State* L);

}  // namespace gcpkg
