-- pocketpy-cli 2.2.0 -- atomic PocketPy command-line interpreter linking libpocketpy.
-- Compatible upstream range: PocketPy 2.x (src2/main.c entrypoint).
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
        local atomic = ctx.use("plugins/recipe").atomic
        local fs = ctx.fs
        local cc = (ctx.has and ctx.has("plugins/systems/cc")) and ctx.use("plugins/systems/cc") or nil
        local _spec = (function()
return {
    build = function(ctx)
        atomic.check_version_range("pocketpy-cli", ctx.version, "2.0.0", "2.99.99")
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        fs.mkdirs(ctx.build_dir)

        local deps = atomic.collect_dep_flags(ctx)
        local objs = cc.compile {
            sources = { util.join(ctx.src, "src2", "main.c") },
            includes = deps.includes,
            defines = { "NDEBUG" },
            flags = { "-std=c11", "-O2" },
            cwd = ctx.src,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec, record = ctx.record, log = ctx.log,
            tag = "pocketpy-cli",
        }
        cc.link {
            objects = objs,
            output = util.join(bindir, "pocketpy"),
            compiler = ctx.compiler.wrapper_cc,
            flags = deps.flat_link_flags,
            cwd = ctx.build_dir,
            exec = ctx.exec, log = ctx.log,
        }
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
