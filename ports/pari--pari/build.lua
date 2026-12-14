-- pari 2.19.1 -- PARI/GP computer algebra system and C number theory library.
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
        local _spec = (function()
return recipe.define {
    build = function(ctx)
        local gmp = ctx.dep("gmp--gmplib")
        ctx.exec({
            "./Configure",
            "--prefix=" .. ctx.prefix,
            "--with-gmp=" .. gmp.prefix,
            "--mt=pthread",
        }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        ctx.exec({ "make", "-j" .. tostring(ctx.jobs or 4), "gp", "lib-sta" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        ctx.exec({ "make", "install", "install-lib-sta" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "pari" },
            binaries = { util.join(ctx.prefix, "bin") },
            link_flags = { "-lpthread", "-ldl", "-lm" },
        }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "pari" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
