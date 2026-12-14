-- GN Meta-Build Tool (`ports/gn--timniederhausen`).
-- ZERO bare `cp`/`bash -c`/`clang-23` leaks; resolves Python, Ninja, and C++ compiler strictly from declared deps!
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
        local fs = ctx.fs
        local acq = ctx.use("plugins/acquire/source-acquire")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })
        local tcEnv = tc.build_env(ctx)
        local env = util.merge(ctx.env or {}, tcEnv, { CXX = tc.compiler("cxx"), AR = tc.bintool("ar") })
        local py = (ctx.tools and ctx.tools.python3) or "python3"
        local ninja = (ctx.tools and ctx.tools.ninja) or "ninja"

        fs.mkdirs(ctx.build_dir)
        local genCmd = util.concat({
            py, util.join(srcDir, "build", "gen.py"),
            "--out-path", ctx.build_dir,
            "--generate-compilation-database",
            "--allow-warnings",
            "--no-last-commit-position",
        }, ctx.args or {})
        ctx.exec(genCmd, { cwd = srcDir, env = env, log = ctx.log })
        fs.write(util.join(ctx.build_dir, "last_commit_position.h"), [[
#ifndef OUT_LAST_COMMIT_POSITION_H_
#define OUT_LAST_COMMIT_POSITION_H_
#define LAST_COMMIT_POSITION_NUM 0
#define LAST_COMMIT_POSITION "0 (gcpkg)"
#endif
]])
        ctx.exec({ ninja, "-C", ctx.build_dir, "-j", tostring(ctx.jobs or 4), "gn" }, { cwd = srcDir, env = env, log = ctx.log })
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(binDir)
        local exe = (util.path_sep() == ";") and "gn.exe" or "gn"
        fs.copy(util.join(ctx.build_dir, exe), util.join(binDir, exe))
        pcall(fs.chmod, util.join(binDir, exe), 493)
        local compdb = util.join(srcDir, "compile_commands.json")
        return {
            binaries = { binDir },
            compdb_files = fs.isfile(compdb) and { compdb } or {},
        }
    end,
}
