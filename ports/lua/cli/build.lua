-- lua-cli 5.4.7 -- atomic Lua 5.4 CLI binaries (lua, luac) linking liblua.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "lua/cli",
    version = "5.4.7",
    description = "Lua 5.4 interpreter (lua) and bytecode compiler (luac) linking atomic liblua",
    license = "MIT",
    homepage = "https://www.lua.org",
    source = {
        url = "https://www.lua.org/ftp/lua-5.4.7.tar.gz",
        sha256 = "9fbf5e28ef86c69858f6d3d34eccc32e911c1a28b4120ff3e84aaa70cfbf1e30",
        strip = 1,
    },
    dependencies = { "lua/liblua" },
    build = function(ctx)
        local dep = assert(ctx.dep("liblua"), "gcpkg: lua-cli requires liblua")
        local srcdir = util.join(ctx.src, "src")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local inc = util.join(dep.prefix, "include")
        local libdir = util.join(dep.prefix, "lib")
        for _, tool in ipairs({ "lua", "luac" }) do
            ctx.exec({
                cc, "-O2", "-DLUA_USE_LINUX",
                "-I" .. inc, "-I" .. srcdir,
                util.join(srcdir, tool .. ".c"),
                "-L" .. libdir,
                "-Wl,-rpath," .. libdir,
                "-Wl,-E",
                "-llua", "-lm", "-ldl",
                "-o", util.join(bindir, tool),
            }, { cwd = srcdir, log = ctx.log })
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
