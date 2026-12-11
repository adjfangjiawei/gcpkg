-- GN adapter. GN is a meta-build system: `gn gen` emits Ninja files, and
-- ninja does the compiling. This module is just a Lua module; ports get it
-- through recipe.gn (or `ctx.build_rule("gn")` for custom hooks).
-- GN itself is untouched and comes from the `gn` SOURCE TOOL PORT, while
-- ninja comes from the `ninja` tool port; dependency_env() puts both on PATH.
--
-- GN writes out/compile_commands.json when --export-compile-commands is used.
-- That native compdb is returned through compdb_files and merged by port.lua
-- into the single compile_commands.json used by clangd.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

function M.gen(o)
    local exec = o.exec or gcpkg.exec
    local src = o.src
    local out = util.abs(o.build_dir or util.join(src, "out"), src)
    fs.mkdirs(out)
    local cmd = { o.gn or "gn", "gen", out, "--export-compile-commands" }
    local args = o.args or {}
    if type(args) == "string" then
        cmd[#cmd + 1] = "--args=" .. args
    elseif #args > 0 then
        cmd[#cmd + 1] = "--args=" .. table.concat(args, " ")
    end
    for _, a in ipairs(o.extra_args or {}) do
        cmd[#cmd + 1] = tostring(a)
    end
    exec(cmd, { cwd = src, log = o.log, env = o.env })
    return out
end

function M.build(o)
    local exec = o.exec or gcpkg.exec
    local out = util.abs(o.build_dir or util.join(o.src, "out"), o.src)
    local cmd = { o.ninja or "ninja", "-C", out,
                  "-j", tostring(o.jobs or gcpkg.sys.nproc()) }
    for _, t in ipairs(o.targets or {}) do
        cmd[#cmd + 1] = tostring(t)
    end
    exec(cmd, { cwd = o.src, log = o.log, env = o.env })
    return out
end

function M.all(o)
    local out = M.gen(o)
    local b = util.merge(o, { build_dir = out })
    M.build(b)
    return { compdb_files = { util.join(out, "compile_commands.json") } }
end

-- Recipe plugin entrypoint: invoked generically by the gcpkg microkernel (`recipe.lua`).
function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.gn or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local a = cfg.args
    if type(a) == "function" then a = a(ctx) end
    if type(a) == "string" then a = { a } end
    local rawArgs = util.concat(mopts.gn_args or {}, util.deepcopy(a or {}), h.feature_args, mopts.override_gn_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        src = srcDir,
        build_dir = ctx.build_dir,
        prefix = ctx.prefix,
        exec = ctx.exec,
        log = ctx.log,
        jobs = opt.jobs or cfg.jobs or ctx.jobs,
        env = ctx.env,
        args = args,
        targets = opt.targets or cfg.targets or {},
        gn = cfg.gn or "gn",
        ninja = cfg.ninja or "ninja",
    }
end

-- Inner project/workspace build entrypoint: invoked generically by `inner.lua`.
function M.run_inner(ctx, opts, compdb, h)
    local files = ctx.inject.files
    local args
    local buildGn = fs.read(util.join(ctx.project_dir, "BUILD.gn")) or ""
    if buildGn:find("gcpkg_include_dirs", 1, true) ~= nil then
        args = fs.read(files.gn_args) or ""
    end
    local result = M.all {
        src = ctx.project_dir,
        build_dir = util.abs(opts.build_dir or ctx.build_dir or files.build_dir),
        exec = ctx.exec, log = ctx.log, jobs = ctx.jobs,
        env = ctx.env, args = args,
        extra_args = { "--root=" .. ctx.project_dir },
    }
    for _, p in ipairs(result.compdb_files or {}) do compdb[#compdb + 1] = p end
    h.collect_compdb(ctx, opts, compdb)
end

return M
