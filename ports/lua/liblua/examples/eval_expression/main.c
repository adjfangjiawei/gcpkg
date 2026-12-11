#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>
#include <stdio.h>

int main(void) {
    lua_State *L = luaL_newstate();
    luaL_openlibs(L);
    if (luaL_dostring(L, "return 6 * 7") != LUA_OK) return 1;
    lua_Integer res = lua_tointeger(L, -1);
    printf("liblua %s result=%lld\n", LUA_RELEASE, (long long)res);
    lua_close(L);
    return res == 42 ? 0 : 2;
}
