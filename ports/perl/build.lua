-- Perl 5 Interpreter (`ports/perl`).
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
        elseif ctx.mode == "apt" then
            local ch = ctx.use("plugins/channels/apt")
            return ch.install(ctx, ctx.mode_def and ctx.mode_def.channel or {})
        end
        local acq = ctx.use("plugins/acquire/source-acquire")
        local src = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local env = util.merge(ctx.env or {}, tc.build_env(ctx))
        local sh = (ctx.tools and ctx.tools.sh) or "sh"
        local makeBin = (ctx.tools and ctx.tools.make) or "make"
        local cfgCmd = util.concat({ sh, "Configure", "-des", "-Dprefix=" .. ctx.prefix, "-Dcc=" .. tc.compiler("cc") }, ctx.args or {})
        ctx.exec(cfgCmd, { cwd = src, env = env, log = ctx.log })
        ctx.exec({ makeBin, "-j" .. tostring(ctx.jobs or 4) }, { cwd = src, env = env, log = ctx.log })
        ctx.exec({ makeBin, "install" }, { cwd = src, env = env, log = ctx.log })
        return { binaries = { util.join(ctx.prefix, "bin") } }
    end,
}
