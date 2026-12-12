#include "LuaValue.h"

#include <algorithm>
#include <limits>

namespace gcpkg {

LuaValue LuaValue::fromLua(lua_State* L, int idx, int maxDepth) {
    if (maxDepth <= 0 || !lua_checkstack(L, 6)) {
        return LuaValue::nil();
    }
    idx = lua_absindex(L, idx);
    switch (lua_type(L, idx)) {
        case LUA_TNIL:
        case LUA_TNONE:
            return LuaValue::nil();
        case LUA_TBOOLEAN:
            return LuaValue::boolean(lua_toboolean(L, idx) != 0);
        case LUA_TNUMBER:
            if (lua_isinteger(L, idx)) {
                return LuaValue::integer(lua_tointeger(L, idx));
            }
            return LuaValue::number(lua_tonumber(L, idx));
        case LUA_TSTRING: {
            std::size_t len = 0;
            const char* s = lua_tolstring(L, idx, &len);
            return LuaValue::string(std::string(s, len));
        }
        case LUA_TTABLE: {
            LuaValue out = LuaValue::makeTable();
            auto& td = *out.table;
            // Capture contiguous 1..N array prefix first.
            lua_Integer arrLen = static_cast<lua_Integer>(lua_rawlen(L, idx));
            if (arrLen > 0) {
                td.array.reserve(static_cast<std::size_t>(arrLen));
                for (lua_Integer i = 1; i <= arrLen; ++i) {
                    lua_rawgeti(L, idx, i);
                    if (lua_isnil(L, -1)) {
                        lua_pop(L, 1);
                        break;
                    }
                    td.array.push_back(fromLua(L, -1, maxDepth - 1));
                    lua_pop(L, 1);
                }
            }
            lua_Integer captured = static_cast<lua_Integer>(td.array.size());
            lua_pushnil(L);
            while (lua_next(L, idx) != 0) {
                bool inArray = false;
                if (lua_type(L, -2) == LUA_TNUMBER && lua_isinteger(L, -2)) {
                    lua_Integer k = lua_tointeger(L, -2);
                    if (k >= 1 && k <= captured) {
                        inArray = true;
                    }
                }
                if (!inArray) {
                    int vt = lua_type(L, -1);
                    // Skip functions/userdata/threads cleanly (not serializable across VMs).
                    if (vt != LUA_TFUNCTION && vt != LUA_TUSERDATA &&
                        vt != LUA_TLIGHTUSERDATA && vt != LUA_TTHREAD) {
                        LuaValue key = fromLua(L, -2, maxDepth - 1);
                        LuaValue val = fromLua(L, -1, maxDepth - 1);
                        if (key.kind != Kind::Nil) {
                            td.map.emplace_back(std::move(key), std::move(val));
                        }
                    }
                }
                lua_pop(L, 1);
            }
            return out;
        }
        default:
            return LuaValue::nil();
    }
}

void LuaValue::pushToLua(lua_State* L) const {
    luaL_checkstack(L, 8, "LuaValue::pushToLua stack overflow");
    switch (kind) {
        case Kind::Nil:
            lua_pushnil(L);
            return;
        case Kind::Bool:
            lua_pushboolean(L, boolVal ? 1 : 0);
            return;
        case Kind::Int:
            lua_pushinteger(L, intVal);
            return;
        case Kind::Number:
            lua_pushnumber(L, numVal);
            return;
        case Kind::String:
            lua_pushlstring(L, strVal.data(), strVal.size());
            return;
        case Kind::Table: {
            if (!table) {
                lua_newtable(L);
                return;
            }
            int narr = static_cast<int>(
                std::min<std::size_t>(table->array.size(), std::numeric_limits<int>::max()));
            int nrec = static_cast<int>(
                std::min<std::size_t>(table->map.size(), std::numeric_limits<int>::max()));
            lua_createtable(L, narr, nrec);
            for (std::size_t i = 0; i < table->array.size(); ++i) {
                table->array[i].pushToLua(L);
                lua_rawseti(L, -2, static_cast<lua_Integer>(i + 1));
            }
            for (const auto& [k, v] : table->map) {
                k.pushToLua(L);
                v.pushToLua(L);
                lua_rawset(L, -3);
            }
            return;
        }
    }
}

}  // namespace gcpkg
