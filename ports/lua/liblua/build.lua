-- liblua 5.4.7 -- atomic embeddable Lua 5.4 C library ONLY (CLI in lua-cli).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local srcdir = util.join(ctx.src, "src")
        local j = tostring(ctx.jobs or 4)
        local cc = ctx.env.CC or "cc"
        local plat = ctx.option and ctx.option("platform", "linux") or "linux"
        ctx.exec({ "make", "-j" .. j, "liblua.a", "CC=" .. cc, "MYCFLAGS=-fPIC -DLUA_USE_LINUX" }, { cwd = srcdir, log = ctx.log })
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        fs.copy(util.join(srcdir, "liblua.a"), util.join(libdir, "liblua.a"))
        for _, h in ipairs({ "lua.h", "luaconf.h", "lualib.h", "lauxlib.h", "lua.hpp" }) do
            fs.copy(util.join(srcdir, h), util.join(incdir, h))
        end
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "lua", "m", "dl" },
            binaries = {},
        }
    end,
}
