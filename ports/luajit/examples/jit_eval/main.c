#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>
#include <luajit.h>
#include <stdio.h>

int main(void) {
    lua_State *L = luaL_newstate();
    luaL_openlibs(L);
    if (luaL_dostring(L, "local s=0; for i=1,10 do s=s+i end; return s") != 0) return 1;
    int res = (int)lua_tointeger(L, -1);
    printf("%s sum(1..10)=%d\n", LUAJIT_VERSION, res);
    lua_close(L);
    return res == 55 ? 0 : 2;
}
