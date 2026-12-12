#pragma once

#include <lua.hpp>

#include <cstdint>
#include <memory>
#include <string>
#include <utility>
#include <vector>

namespace gcpkg {

// Zero-JSON cross-VM value representation for passing Lua values cleanly
// between the coordinator lua_State and concurrent worker lua_State threads.
struct LuaValue {
    enum class Kind : uint8_t { Nil, Bool, Int, Number, String, Table };

    Kind kind = Kind::Nil;
    bool boolVal = false;
    lua_Integer intVal = 0;
    double numVal = 0.0;
    std::string strVal;

    struct TableData {
        std::vector<LuaValue> array;  // 1-based contiguous prefix (stored 0-based)
        std::vector<std::pair<LuaValue, LuaValue>> map;
    };
    std::shared_ptr<TableData> table;

    static LuaValue nil() { return LuaValue{}; }
    static LuaValue boolean(bool b) {
        LuaValue v;
        v.kind = Kind::Bool;
        v.boolVal = b;
        return v;
    }
    static LuaValue integer(lua_Integer i) {
        LuaValue v;
        v.kind = Kind::Int;
        v.intVal = i;
        return v;
    }
    static LuaValue number(double d) {
        LuaValue v;
        v.kind = Kind::Number;
        v.numVal = d;
        return v;
    }
    static LuaValue string(std::string s) {
        LuaValue v;
        v.kind = Kind::String;
        v.strVal = std::move(s);
        return v;
    }
    static LuaValue makeTable() {
        LuaValue v;
        v.kind = Kind::Table;
        v.table = std::make_shared<TableData>();
        return v;
    }

    static LuaValue fromLua(lua_State* L, int idx, int maxDepth = 64);
    void pushToLua(lua_State* L) const;
};

}  // namespace gcpkg
