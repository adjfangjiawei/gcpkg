local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local _ruleDir = _G.GCPKG_RULE_DIR
local _bsMeta = nil
local function bs_meta()
    if _bsMeta then return _bsMeta end
    if _ruleDir then
        local fsMod = require("gcpkg.fs")
        local p = util.join(_ruleDir, "features.yaml")
        if fsMod.isfile(p) then
            local ok, parsed = pcall(yaml.parse, fsMod.read(p) or "")
            if ok and type(parsed) == "table" and type(parsed.build_system) == "table" then
                _bsMeta = parsed.build_system
                return _bsMeta
            end
        end
    end
    _bsMeta = {}
    return _bsMeta
end
local M = {}

-- make.run { cwd, targets={"install"}, vars={CC=...}, jobs, exec, log, env }
function M.run(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local cmd = { o.program or "make", "-j", tostring(o.jobs or gcpkg.sys.nproc()) }
    for _, k in ipairs(util.keys(o.vars or {})) do
        cmd[#cmd + 1] = k .. "=" .. tostring(o.vars[k])
    end
    for _, t in ipairs(o.targets or {}) do
        cmd[#cmd + 1] = t
    end
    return exec(cmd, { cwd = o.cwd, log = o.log, env = o.env })
end

function M.install(o)
    o = o or {}
    local targets = (type(o.targets) == "table" and #o.targets > 0) and o.targets or { "install" }
    return M.run(util.merge(o, { targets = targets }))
end

function M.all(o)
    o = o or {}
    M.run(util.merge(o, { cwd = o.cwd or o.src }))
    if o.install_target ~= "" then
        M.install(util.merge(o, {
            cwd = o.cwd or o.src,
            targets = { o.install_target or "install" },
        }))
    end
    return {}
end

function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.make or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local vars = util.merge(
        mopts.vars or {},
        type(cfg.vars) == "function" and cfg.vars(ctx) or cfg.vars or {},
        mopts.override_vars or {}
    )
    local comp = ctx.compiler or {}
    if not vars.CC and comp.wrapper_cc then vars.CC = comp.wrapper_cc end
    if not vars.CXX and comp.wrapper_cxx then vars.CXX = comp.wrapper_cxx end
    local rawTargets = opt.targets or (type(cfg.targets) == "function" and cfg.targets(ctx) or cfg.targets) or {}
    local targets = util.deepcopy(rawTargets)
    if cfg.pass_args ~= false then
        local allArgs = h.options.apply_args(h.feature_args or {}, opt)
        for _, a in ipairs(allArgs) do
            local k, v = tostring(a):match("^([%w_]+)=(.*)$")
            if k then
                vars[k] = v
            else
                targets[#targets + 1] = a
            end
        end
    end
    for k, v in pairs(opt.vars or {}) do vars[k] = v end
    local buildEnv = h.with_build_type_env(ctx.env, h.build_type, opt.pic)
    local program = opt.program or cfg.program
    M.run {
        program = program,
        cwd = srcDir, exec = ctx.exec, log = ctx.log,
        jobs = opt.jobs or cfg.jobs or ctx.jobs, env = buildEnv,
        vars = vars, targets = targets,
    }
    local installTarget = opt.install_target ~= nil and opt.install_target or cfg.install_target
    if installTarget and installTarget ~= "" then
        M.run {
            program = program,
            cwd = srcDir, exec = ctx.exec, log = ctx.log,
            jobs = opt.jobs or cfg.jobs or ctx.jobs, env = buildEnv,
            vars = vars, targets = { installTarget },
        }
    end
    return {}
end

-- Dependency injection plugin hooks: invoked generically by `lua/gcpkg/inject.lua`.
local fs = require("gcpkg.fs")
local toolchain = require("gcpkg.toolchain")

local function makeValue(s)
    return (tostring(s or ""):gsub("\\", "\\\\"):gsub("#", "\\#"):gsub("%$", "$$"))
end

function M.inject_prepare(ictx)
    local dir, h = ictx.dir, ictx.helpers
    local mkFile = util.join(dir, "gcpkg-flags.mk")
    local wrapper = util.join(dir, "gcpkg-make.sh")
    return {
        files = { make_flags = mkFile, make_wrapper = wrapper },
        env = {
            GCPKG_MAKE_FLAGS_FILE = mkFile,
            MAKE_FLAGS_FILE = mkFile,
        },
        env_lines = {
            "export GCPKG_MAKE_FLAGS_FILE=" .. h.shquote(mkFile),
            "export MAKE_FLAGS_FILE=" .. h.shquote(mkFile),
        },
    }
end

function M.inject_write(ictx)
    local f, files, h = ictx.flags, ictx.files, ictx.helpers
    local function joinFlags(...)
        local parts = {}
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if type(v) == "table" then
                for _, item in ipairs(v) do
                    if item and tostring(item) ~= "" then parts[#parts + 1] = tostring(item) end
                end
            elseif v and tostring(v) ~= "" then
                parts[#parts + 1] = tostring(v)
            end
        end
        return table.concat(parts, " ")
    end
    local okTcF, tcFlags = pcall(toolchain.flags)
    tcFlags = (okTcF and type(tcFlags) == "table") and tcFlags or {}
    local okCxxF, cxxAbiFlags = pcall(toolchain.cxx_abi_flags)
    cxxAbiFlags = (okCxxF and type(cxxAbiFlags) == "table") and cxxAbiFlags or {}
    local okAbiL, abiLinkFlags = pcall(toolchain.abi_link_flags)
    abiLinkFlags = (okAbiL and type(abiLinkFlags) == "table") and abiLinkFlags or {}
    local okLdF, ldFlags = pcall(toolchain.linker_flags)
    ldFlags = (okLdF and type(ldFlags) == "table") and ldFlags or {}

    local lines = {
        "# Generated by gcpkg (systems/make plugin) -- include from a Makefile with `-include`.",
        "GCPKG_ROOT := " .. makeValue(files.root),
        "GCPKG_INJECT_DIR := " .. makeValue(files.dir),
        "GCPKG_TARGET_TRIPLET := " .. makeValue(files.triplet),
        "GCPKG_INSTALL_PREFIX := " .. makeValue(files.install_prefix),
        "GCPKG_PKG_CONFIG_PATH := " .. makeValue(h.colon(f.pkgconfig_dirs)),
        "GCPKG_INCLUDE_PATH := " .. makeValue(h.colon(f.includes)),
        "GCPKG_LIBRARY_PATH := " .. makeValue(h.colon(f.libdirs)),
        "GCPKG_CPPFLAGS := " .. makeValue(f.cppflags),
        "GCPKG_CFLAGS := " .. makeValue(joinFlags(f.cppflags, tcFlags)),
        "GCPKG_CXXFLAGS := " .. makeValue(joinFlags(f.cppflags, tcFlags, cxxAbiFlags)),
        "GCPKG_LDFLAGS := " .. makeValue(joinFlags(f.ldflags, tcFlags, abiLinkFlags, ldFlags)),
        "GCPKG_LDLIBS := " .. makeValue(f.ldlibs),
    }
    for _, k in ipairs(util.keys(ictx.make_vars or {})) do
        lines[#lines + 1] = k .. " := " .. makeValue(ictx.make_vars[k])
    end
    fs.write(files.make_flags, table.concat(lines, "\n") .. "\n")

    local function shDefault(s)
        return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"')
               :gsub("%$", "\\$"):gsub("`", "\\`")
    end
    local function compilerDefault(kind)
        local ok, value = pcall(toolchain.compiler, kind)
        return (ok and value and value ~= "" and value) or ""
    end
    local ccDefault = shDefault(compilerDefault("cc"))
    local cxxDefault = shDefault(compilerDefault("cxx"))
    local ccArg = ccDefault ~= "" and (" \"CC=${CC:-" .. ccDefault .. "}\"") or " \"CC=${CC}\""
    local cxxArg = cxxDefault ~= "" and (" \"CXX=${CXX:-" .. cxxDefault .. "}\"") or " \"CXX=${CXX}\""
    h.write_wrapper(files.make_wrapper,
        ". " .. h.shquote(files.env) .. "\nexec make" ..
        ccArg .. cxxArg ..
        " \"CPPFLAGS=${CPPFLAGS}\" \"CFLAGS=${CFLAGS}\" \"CXXFLAGS=${CXXFLAGS}\"" ..
        " \"LDFLAGS=${LDFLAGS}\" \"LDLIBS=${LDLIBS}\"" ..
        " \"PREFIX=" .. shDefault(files.install_prefix) .. "\" \"$@\"\n")
    return { executables = { files.make_wrapper } }
end

local function makefileHasInstall(src)
    for _, name in ipairs(bs_meta().markers or { "Makefile", "makefile", "GNUmakefile" }) do
        local text = fs.read(util.join(src, name))
        if text and (text:match("[\r\n]%s*install%s*:") or text:match("^%s*install%s*:")) then
            return true
        end
    end
    return false
end

function M.run_inner(ctx, opts, compdb, h)
    opts = opts or {}
    local files = (ctx and ctx.inject and ctx.inject.files) or {}
    local env = ctx.env or {}
    local function compilerDefault(kind)
        local ok, value = pcall(toolchain.compiler, kind)
        return (ok and value and value ~= "" and value) or nil
    end
    local vars = {
        CC = env.CC or (ctx.compiler or {}).wrapper_cc or compilerDefault("cc"),
        CXX = env.CXX or (ctx.compiler or {}).wrapper_cxx or compilerDefault("cxx"),
        CPPFLAGS = env.CPPFLAGS or "", CFLAGS = env.CFLAGS or "",
        CXXFLAGS = env.CXXFLAGS or "", LDFLAGS = env.LDFLAGS or "",
        LDLIBS = env.LDLIBS or "", PREFIX = files.install_prefix,
    }
    local common = {
        cwd = ctx.project_dir, exec = ctx.exec, log = ctx.log,
        jobs = ctx.jobs, env = ctx.env, vars = vars,
    }
    M.run(common)
    if makefileHasInstall(ctx.project_dir) then
        M.run(util.merge(common, { targets = { "install" } }))
    end
    h.collect_compdb(ctx, opts, compdb)
end

function M.translate_option(def, val, isOverridden, res)
    if not def.var then return false end
    local k = tostring(def.var)
    local v
    if type(val) == "boolean" then
        v = val and tostring(def.on_value or "1") or tostring(def.off_value or "0")
    else
        v = tostring(val)
    end
    res.vars[k] = v
    if isOverridden then res.override_vars[k] = v end
    return true
end

function M.describe_option(def)
    if def.var then return tostring(def.var) .. "=..." end
    return nil
end

return M
