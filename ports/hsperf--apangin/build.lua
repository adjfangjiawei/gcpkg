-- hsperf 1.0 -- Read HotSpot JVM performance counters directly from shared memory.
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
        local recipe = ctx.use("plugins/recipe")
        local fs = ctx.fs
        local _spec = (function()
return recipe.define {
    build = function(ctx)
        local bindir = util.join(ctx.prefix, "bin")
        local incdir = util.join(ctx.prefix, "include")
        fs.mkdirs(bindir); fs.mkdirs(incdir)
        ctx.exec({ "make", "CC=" .. (ctx.cc or "clang") }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        ctx.exec({ "cp", "-a", util.join(ctx.src, "hsperf"), util.join(bindir, "hsperf") }, { log = ctx.log })
        ctx.exec({ "bash", "-c", "cp -a *.h " .. incdir .. "/ 2>/dev/null || true" }, { cwd = ctx.src, log = ctx.log })
        return { includes = { incdir }, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        binaries = { "@PREFIX@/bin" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
