-- liblua 5.4.7 -- atomic embeddable Lua 5.4 C library ONLY (CLI in lua-cli).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "lua/liblua",
    version = "5.4.7",
    description = "Embeddable Lua 5.4 C runtime library (atomic core)",
    license = "MIT",
    homepage = "https://www.lua.org",
    source = {
        url = "https://www.lua.org/ftp/lua-5.4.7.tar.gz",
        sha256 = "9fbf5e28ef86c69858f6d3d34eccc32e911c1a28b4120ff3e84aaa70cfbf1e30",
        strip = 1,
    },
    dependencies = {},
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
