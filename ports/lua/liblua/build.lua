-- liblua 5.4.7 -- atomic embeddable Lua 5.4 C library ONLY (CLI in lua-cli).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local fs = ctx.fs
        local _spec = (function()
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
