#include <lua.h>
#include <lauxlib.h>
#include <stdio.h>

int main(void) {
    lua_State *L = luaL_newstate();
    luaL_dostring(L, "return 100 + 23");
    int v = (int)lua_tointeger(L, -1);
    printf("lua umbrella result=%d\n", v);
    lua_close(L);
    return v == 123 ? 0 : 1;
}
