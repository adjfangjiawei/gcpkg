-- GN adapter. GN is a meta-build system: `gn gen` emits Ninja files, and
-- ninja does the compiling. This module is just a Lua module; ports get it
-- through recipe.gn (or `ctx.build_rule("gn")` for custom hooks).
-- GN itself is untouched and comes from `toolchains/gn--timniederhausen`, while
-- ninja comes from `toolchains/ninja--ninja-build`; dependency_env() puts both on PATH.
--
-- GN writes out/compile_commands.json when --export-compile-commands is used.
-- That native compdb is returned through compdb_files and merged by port.lua
-- into the single compile_commands.json used by clangd.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

function M.gen(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local src = assert(o.src, "gn.gen: missing src")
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
    o = o or {}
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
    o = o or {}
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
    opts = opts or {}
    local files = (ctx and ctx.inject and ctx.inject.files) or {}
    local args
    local buildGn = fs.read(util.join(ctx.project_dir, "BUILD.gn")) or ""
    if buildGn:find("gcpkg_", 1, true) ~= nil and files.gn_args then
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

-- Dependency injection plugin hooks: invoked generically by `lua/gcpkg/inject.lua`.
local json = require("gcpkg.json")
local toolchain = require("gcpkg.toolchain")

local function jsonList(list)
    if type(list) ~= "table" or #list == 0 then return "[]" end
    return json.encode(list)
end

function M.inject_prepare(ictx)
    local dir, h = ictx.dir, ictx.helpers
    local gni = util.join(dir, "gcpkg-gn.gni")
    local args = util.join(dir, "gcpkg-gn-args.gn")
    local wrapper = util.join(dir, "gcpkg-gn.sh")
    return {
        files = { gn_gni = gni, gn_args = args, gn_wrapper = wrapper },
        env = {
            GCPKG_GN_GNI = gni,
            GCPKG_GN_ARGS_FILE = args,
            GN_GNI_FILE = gni,
        },
        env_lines = {
            "export GCPKG_GN_GNI=" .. h.shquote(gni),
            "export GCPKG_GN_ARGS_FILE=" .. h.shquote(args),
            "export GN_GNI_FILE=" .. h.shquote(gni),
        },
        make_vars = {
            GCPKG_GN_GNI = gni,
        },
    }
end

function M.inject_write(ictx)
    local f, files, h = ictx.flags, ictx.files, ictx.helpers
    local tcFlags = toolchain.flags()
    local cFlags = util.uniq(util.concat(f.cflags, tcFlags))
    local cxxFlags = util.uniq(util.concat(f.cflags, tcFlags, toolchain.cxx_abi_flags()))
    local ldFlags = util.uniq(util.concat(f.link_args, tcFlags, toolchain.abi_link_flags(), toolchain.linker_flags()))
    local function line(name, value) return name .. " = " .. value end
    local assignments = {
        line("gcpkg_root", json.encode(files.root)),
        line("gcpkg_inject_dir", json.encode(files.dir)),
        line("gcpkg_target_triplet", json.encode(files.triplet)),
        line("gcpkg_install_prefix", json.encode(files.install_prefix)),
        line("gcpkg_deps_json", json.encode(files.deps)),
        line("gcpkg_prefixes", jsonList(f.prefixes)),
        line("gcpkg_include_dirs", jsonList(f.includes)),
        line("gcpkg_lib_dirs", jsonList(f.libdirs)),
        line("gcpkg_bin_dirs", jsonList(f.binaries)),
        line("gcpkg_defines", jsonList(f.defines)),
        line("gcpkg_libs", jsonList(f.libs)),
        line("gcpkg_cflags", jsonList(cFlags)),
        line("gcpkg_cflags_c", jsonList(cFlags)),
        line("gcpkg_cflags_cc", jsonList(cxxFlags)),
        line("gcpkg_ldflags", jsonList(ldFlags)),
        line("gcpkg_pkg_config_path", json.encode(h.colon(f.pkgconfig_dirs))),
    }
    if files.conan then assignments[#assignments + 1] = line("gcpkg_conan_json", json.encode(files.conan)) end
    if files.canon then assignments[#assignments + 1] = line("gcpkg_canon_json", json.encode(files.canon)) end
    local gniOut = util.concat({
        "# Generated by gcpkg (systems/gn plugin) -- optional GN import, never written into the source tree.",
        "# A GN project may `import(\"//path/to/gcpkg-gn.gni\")` and use these lists.",
    }, assignments)
    fs.write(files.gn_gni, table.concat(gniOut, "\n") .. "\n")
    fs.write(files.gn_args, table.concat(assignments, "\n") .. "\n")
    h.write_wrapper(files.gn_wrapper,
        ". " .. h.shquote(files.env) .. "\nexec gn gen --export-compile-commands --root=" ..
        h.shquote(files.project_dir) .. " \"$@\"\n")
    return { executables = { files.gn_wrapper } }
end

function M.translate_option(def, val, isOverridden, res)
    if not def.gn then return false end
    local expr
    if type(val) == "boolean" then
        expr = tostring(def.gn) .. "=" .. (val and "true" or "false")
    elseif type(val) == "number" then
        expr = tostring(def.gn) .. "=" .. tostring(val)
    else
        expr = tostring(def.gn) .. '="' .. tostring(val) .. '"'
    end
    res.gn_args = res.gn_args or {}
    res.override_gn_args = res.override_gn_args or {}
    res.gn_args[#res.gn_args + 1] = expr
    if isOverridden then res.override_gn_args[#res.override_gn_args + 1] = expr end
    return true
end

function M.describe_option(def)
    if def.gn then return "gn:" .. tostring(def.gn) end
    return nil
end

return M
