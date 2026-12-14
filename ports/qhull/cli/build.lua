-- qhull-cli 2020.2 -- atomic Qhull CLI tools (qconvex, qdelaunay, qhalf, qhull, qvoronoi, rbox) linking libqhull.
-- Compatible upstream range: Qhull 2020.x / v8.x.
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
local APPS = {
    { name = "qconvex",   src = "src/qconvex/qconvex_r.c" },
    { name = "qdelaunay", src = "src/qdelaunay/qdelaun_r.c" },
    { name = "qhalf",     src = "src/qhalf/qhalf_r.c" },
    { name = "qhull",     src = "src/qhull/unix_r.c" },
    { name = "qvoronoi",  src = "src/qvoronoi/qvoronoi_r.c" },
    { name = "rbox",      src = "src/rbox/rbox_r.c" },
}

return {
    build = function(ctx)
        atomic.check_version_range("qhull-cli", ctx.version, "2020.0", "2020.99")
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        fs.mkdirs(ctx.build_dir)

        local deps = atomic.collect_dep_flags(ctx, {
            lib_filter = function(l) return l == "qhullstatic_r" or l == "qhull_r" end,
        })

        for _, app in ipairs(APPS) do
            local objs = cc.compile {
                sources = { util.join(ctx.src, app.src) },
                includes = deps.includes,
                defines = {},
                flags = { "-O2" },
                cwd = ctx.src,
                outdir = util.join(ctx.build_dir, "obj_" .. app.name),
                compiler = ctx.compiler.wrapper_cc,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = "qhull-cli",
            }
            cc.link {
                objects = objs,
                output = util.join(bindir, app.name),
                compiler = ctx.compiler.wrapper_cc,
                flags = deps.flat_link_flags,
                cwd = ctx.build_dir,
                exec = ctx.exec, log = ctx.log,
            }
        end

        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
