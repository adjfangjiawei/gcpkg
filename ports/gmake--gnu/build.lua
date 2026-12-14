-- GNU Make (`ports/gmake--gnu`) (Boundary #32).
-- Acyclic source bootstrap via upstream `./configure && sh ./build.sh && ./make install`:
-- requires ZERO pre-existing `make` and has ZERO cycle with `plugins/systems/make` or `autotools`!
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
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local env = util.merge(ctx.env or {}, tc.build_env(ctx))
        local sh = (ctx.tools and ctx.tools.sh) or "sh"

        local cfgCmd = util.concat(
            { sh, util.join(srcDir, "configure"), "--prefix=" .. ctx.prefix, "--without-guile", "--disable-nls" },
            ctx.args or {}
        )
        ctx.exec(cfgCmd, { cwd = ctx.build_dir, env = env, log = ctx.log })
        ctx.exec({ sh, util.join(ctx.build_dir, "build.sh") }, { cwd = ctx.build_dir, env = env, log = ctx.log })
        local builtMake = util.join(ctx.build_dir, "make")
        ctx.exec({ builtMake, "install" }, { cwd = ctx.build_dir, env = env, log = ctx.log })
        local binDir = util.join(ctx.prefix, "bin")
        local gmakeLink = util.join(binDir, "gmake")
        if ctx.fs.isfile(util.join(binDir, "make")) and not ctx.fs.exists(gmakeLink) then
            ctx.fs.symlink("make", gmakeLink)
        end
        return { binaries = { binDir } }
    end,
}
