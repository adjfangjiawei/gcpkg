-- CMake Build Tool Port (`ports/cmake--kitware`) (Boundaries #41, #46).
-- ZERO bare `mv`, ZERO hardcoded URLs in Lua, ZERO cycle with `plugins/systems/cmake`!
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end

        local acq = ctx.use("plugins/acquire/source-acquire")
        local scopeAdapter = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end }

        if ctx.mode == "binary" then
            local extracted = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = scopeAdapter,
                cache_dir = ctx.cache_dir,
                port_dir = ctx.port_dir,
                log = ctx.log,
            })
            ctx.fs.copy_tree(extracted, ctx.prefix)
            return { binaries = { util.join(ctx.prefix, "bin") } }
        end

        -- `mode=source`: bootstrap via `./bootstrap` + `ports/gmake--gnu` (acyclic, ZERO `systems/cmake` dep!)
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = scopeAdapter,
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local tcEnv = tc.build_env(ctx)
        local env = util.merge(ctx.env or {}, tcEnv)
        local sh = (ctx.tools and ctx.tools.sh) or "sh"
        local makeBin = (ctx.tools and ctx.tools.make) or "make"
        local jobs = tostring(ctx.jobs or 4)

        local bootCmd = util.concat(
            { sh, util.join(srcDir, "bootstrap"), "--prefix=" .. ctx.prefix, "--parallel=" .. jobs, "--no-system-libs" },
            ctx.args or {}
        )
        ctx.exec(bootCmd, { cwd = ctx.build_dir, env = env, log = ctx.log })
        ctx.exec({ makeBin, "-j" .. jobs }, { cwd = ctx.build_dir, env = env, log = ctx.log })
        ctx.exec({ makeBin, "install" }, { cwd = ctx.build_dir, env = env, log = ctx.log })
        return { binaries = { util.join(ctx.prefix, "bin") } }
    end,
}
