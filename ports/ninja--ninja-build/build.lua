-- Ninja Parallel Build Executor (`ports/ninja--ninja-build`) (Section 5).
-- Source mode invokes `ports/cmake--kitware` + `ports/gmake--gnu` directly (`-G "Unix Makefiles"`)
-- so Ninja has ZERO dependency cycle with `plugins/systems/cmake` or `plugins/systems/ninja`!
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
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local env = util.merge(ctx.env or {}, tc.build_env(ctx))
        local cmakeBin = (ctx.tools and ctx.tools.cmake) or "cmake"
        local isWin = (util.path_sep() == ";")
        local gen = isWin and "MinGW Makefiles" or "Unix Makefiles"
        local jobs = tostring(ctx.jobs or 4)

        local cfgCmd = util.concat({
            cmakeBin, "-S", srcDir, "-B", ctx.build_dir,
            "-G", gen,
            "-DCMAKE_BUILD_TYPE=Release",
            "-DCMAKE_INSTALL_PREFIX=" .. ctx.prefix,
            "-DBUILD_TESTING=OFF",
            "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
        }, ctx.args or {})
        ctx.exec(cfgCmd, { cwd = srcDir, env = env, log = ctx.log })
        ctx.exec({ cmakeBin, "--build", ctx.build_dir, "--parallel", jobs }, { cwd = ctx.build_dir, env = env, log = ctx.log })
        ctx.exec({ cmakeBin, "--install", ctx.build_dir }, { cwd = ctx.build_dir, env = env, log = ctx.log })
        local compdb = util.join(ctx.build_dir, "compile_commands.json")
        return {
            binaries = { util.join(ctx.prefix, "bin") },
            compdb_files = ctx.fs.isfile(compdb) and { compdb } or {},
        }
    end,
}
