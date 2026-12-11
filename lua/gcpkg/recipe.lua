-- Declarative port recipes: the bottom layer of the port ecosystem.
--
-- A library that uses a stock build system can be described in ~15 lines:
--   local recipe = require("gcpkg.recipe")
--   return recipe.cmake {
--     name="zlib", version="1.3.1", source={url=..., sha256=...},
--     exports={includes={"@PREFIX@/include"}, libdirs={"@LIBDIR@"}, libs={"z"}},
--   }
-- Every configurable option (linkage, build_type, pic, CMake defines, Meson
-- options, configure/build args, Make vars, generator, targets, env, etc.) can
-- be overridden from the project's gcpkg.yaml / gcpkg.lua / CLI without editing
-- the port's build.lua.
--
-- Supported kinds: cmake, meson, autotools, make, gn, python, cargo, header, auto.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local optionsMod = require("gcpkg.options")
local M = {}

local function autoLibDir(ctx)
    for _, name in ipairs({ "lib64", "lib" }) do
        local p = util.join(ctx.prefix, name)
        if fs.isdir(p) then
            return p
        end
    end
    return util.join(ctx.prefix, "lib")
end

local function expand(ctx, list)
    local out = {}
    for _, item in ipairs(list or {}) do
        if type(item) == "function" then
            local value = item(ctx)
            if type(value) == "table" then
                for _, v in ipairs(value) do
                    out[#out + 1] = tostring(v)
                end
            elseif value then
                out[#out + 1] = tostring(value)
            end
        else
            local s = tostring(item):gsub("@PREFIX@", ctx.prefix):gsub("@LIBDIR@", autoLibDir(ctx))
            out[#out + 1] = s
        end
    end
    return out
end

local function dependencyPrefixes(ctx)
    local out = {}
    for _, m in ipairs(ctx.all_dependencies or ctx.dependencies or {}) do
        if m.prefix then
            out[#out + 1] = m.prefix
        end
    end
    return util.uniq(out)
end

local function mesonBuildType(bt)
    if not bt then return nil end
    local l = tostring(bt):lower()
    if l == "release" then return "release" end
    if l == "debug" then return "debug" end
    if l == "relwithdebinfo" or l == "debugoptimized" then return "debugoptimized" end
    if l == "minsizerel" or l == "minsize" then return "minsize" end
    return tostring(bt)
end

local function buildTypeCFlags(bt)
    if not bt then return nil end
    local l = tostring(bt):lower()
    if l == "debug" then return "-O0 -g" end
    if l == "release" then return "-O2 -DNDEBUG" end
    if l == "relwithdebinfo" or l == "debugoptimized" then return "-O2 -g" end
    if l == "minsizerel" or l == "minsize" then return "-Os -DNDEBUG" end
    return nil
end

local function withBuildTypeEnv(env, bt, pic)
    local extra = {}
    local f = buildTypeCFlags(bt)
    if f then extra[#extra + 1] = f end
    if pic == true then extra[#extra + 1] = "-fPIC" end
    if #extra == 0 then return env end
    local add = table.concat(extra, " ")
    local out = util.deepcopy(env or {})
    local function addTo(k)
        local cur = util.trim(out[k] or "")
        out[k] = cur ~= "" and (cur .. " " .. add) or add
    end
    addTo("CFLAGS")
    addTo("CXXFLAGS")
    return out
end

local function run_kind(kind, spec, ctx, featureArgs)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local linkage = ctx.linkage and ctx.linkage() or opt.linkage
    local buildType = ctx.build_type and ctx.build_type() or opt.build_type
    local srcBase = opt.source_subdir and util.join(ctx.src, opt.source_subdir) or ctx.src

    if kind == "auto" then
        local auto = require("gcpkg.build.auto")
        local detected = auto.available(srcBase)
        if detected == "cmake" or detected == "meson" or detected == "autotools" or
           detected == "make" or detected == "gn" or detected == "python" or
           detected == "cargo" then
            return run_kind(detected, spec, ctx, featureArgs)
        end
        return auto.all {
            src = srcBase, build_dir = ctx.build_dir, prefix = ctx.prefix,
            exec = ctx.exec, log = ctx.log, jobs = opt.jobs or ctx.jobs,
            env = ctx.env,
        }
    end

    if kind == "cmake" then
        local cmake = require("gcpkg.build.cmake")
        local cfg = spec.cmake or {}
        local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                       or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
        -- Layer order (lowest -> highest priority):
        --   manifest option defaults -> recipe defines -> manifest option user overrides
        --   -> universal build_type/pic/linkage -> raw project defines.
        local recipeDefines = type(cfg.defines) == "function" and cfg.defines(ctx) or cfg.defines or {}
        local defines = util.merge(mopts.defines or {}, recipeDefines, mopts.override_defines or {})
        local prefixes = dependencyPrefixes(ctx)
        if #prefixes > 0 and not defines.CMAKE_PREFIX_PATH then
            defines.CMAKE_PREFIX_PATH = table.concat(prefixes, ";")
        end

        -- Project-level universal options override hardcoded recipe defaults.
        if buildType then
            defines.CMAKE_BUILD_TYPE = buildType
        end
        if opt.pic ~= nil then
            defines.CMAKE_POSITION_INDEPENDENT_CODE = opt.pic and "ON" or "OFF"
        end
        if linkage == "shared" then
            defines.BUILD_SHARED_LIBS = "ON"
        elseif linkage == "static" then
            defines.BUILD_SHARED_LIBS = "OFF"
        end

        -- Explicit remove_defines unsets hardcoded recipe defines.
        for _, k in ipairs(opt.remove_defines or {}) do
            defines[tostring(k)] = nil
        end
        -- Project defines win over recipe defaults; `false` / `"__unset__"` unsets a key.
        for k, v in pairs(opt.defines or {}) do
            if v == false or v == "__unset__" then
                defines[tostring(k)] = nil
            else
                defines[tostring(k)] = tostring(v)
            end
        end

        -- Order: recipe args -> feature args -> manifest override args -> project remove_args/args.
        local rawArgs = util.concat(util.deepcopy(cfg.args or {}), featureArgs, mopts.override_args or {})
        local args = optionsMod.apply_args(rawArgs, opt)

        -- Ensure manifest overrides, universal linkage/build_type/pic, and explicit
        -- project `defines` ALWAYS win even over feature args.
        for _, k in ipairs(util.keys(mopts.override_defines or {})) do
            args[#args + 1] = "-D" .. tostring(k) .. "=" .. tostring(mopts.override_defines[k])
        end
        if opt.build_type then
            args[#args + 1] = "-DCMAKE_BUILD_TYPE=" .. tostring(buildType)
        end
        if opt.pic ~= nil then
            args[#args + 1] = "-DCMAKE_POSITION_INDEPENDENT_CODE=" .. (opt.pic and "ON" or "OFF")
        end
        if opt.linkage == "shared" then
            args[#args + 1] = "-DBUILD_SHARED_LIBS=ON"
        elseif opt.linkage == "static" then
            args[#args + 1] = "-DBUILD_SHARED_LIBS=OFF"
        end
        for _, k in ipairs(util.keys(opt.defines or {})) do
            local v = opt.defines[k]
            if v ~= false and v ~= "__unset__" then
                args[#args + 1] = "-D" .. tostring(k) .. "=" .. tostring(v)
            end
        end

        return cmake.all {
            src = srcDir,
            build_dir = ctx.build_dir,
            prefix = ctx.prefix,
            exec = ctx.exec,
            log = ctx.log,
            jobs = opt.jobs or cfg.jobs or ctx.jobs,
            env = ctx.env,
            defines = defines,
            args = args,
            targets = opt.targets or cfg.targets,
            build_args = opt.build_args or cfg.build_args,
            no_probe = (opt.cmake_no_probe ~= nil) and opt.cmake_no_probe or cfg.no_probe,
            configure_budget = opt.configure_budget or cfg.configure_budget,
            generator = opt.generator or cfg.generator or ctx.env.GCPKG_CMAKE_GENERATOR
                        or gcpkg.sys.getenv("GCPKG_CMAKE_GENERATOR"),
        }

    elseif kind == "meson" then
        local meson = require("gcpkg.build.meson")
        local cfg = spec.meson or {}
        local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                       or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
        local recipeOptions = type(cfg.options) == "function" and cfg.options(ctx) or cfg.options or {}
        local options = util.merge(mopts.meson_options or {}, recipeOptions, mopts.override_meson_options or {})
        if cfg.auto_features then
            options.auto_features = cfg.auto_features
        end
        if linkage == "shared" or linkage == "static" or linkage == "both" then
            options.default_library = linkage
        end
        if opt.pic ~= nil then
            options.b_pic = opt.pic and "true" or "false"
        end
        for _, k in ipairs(opt.remove_options or {}) do
            options[tostring(k)] = nil
        end
        for k, v in pairs(opt.options or {}) do
            if v == false or v == "__unset__" then
                options[tostring(k)] = nil
            else
                options[tostring(k)] = tostring(v)
            end
        end

        local rawArgs = util.concat(util.deepcopy(cfg.args or {}), featureArgs, mopts.override_args or {})
        local args = optionsMod.apply_args(rawArgs, opt)
        for _, k in ipairs(util.keys(mopts.override_meson_options or {})) do
            args[#args + 1] = "-D" .. tostring(k) .. "=" .. tostring(mopts.override_meson_options[k])
        end
        for _, k in ipairs(util.keys(opt.options or {})) do
            local v = opt.options[k]
            if v ~= false and v ~= "__unset__" then
                args[#args + 1] = "-D" .. tostring(k) .. "=" .. tostring(v)
            end
        end

        return meson.all {
            src = srcDir,
            build_dir = ctx.build_dir,
            prefix = ctx.prefix,
            exec = ctx.exec,
            log = ctx.log,
            jobs = opt.jobs or cfg.jobs or ctx.jobs,
            env = ctx.env,
            options = options,
            args = args,
            build_args = opt.build_args,
            libdir = cfg.libdir,
            buildtype = mesonBuildType(buildType) or cfg.buildtype,
            wrap_mode = cfg.wrap_mode,
        }

    elseif kind == "autotools" then
        local autotools = require("gcpkg.build.autotools")
        local cfg = spec.autotools or {}
        local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir) or ctx.src
        local cfgArgs = type(cfg.args) == "function" and cfg.args(ctx)
                        or cfg.args or {}
        local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfgArgs), featureArgs, mopts.override_args or {})
        if linkage == "shared" then
            rawArgs[#rawArgs + 1] = "--enable-shared"
            rawArgs[#rawArgs + 1] = "--disable-static"
        elseif linkage == "static" then
            rawArgs[#rawArgs + 1] = "--disable-shared"
            rawArgs[#rawArgs + 1] = "--enable-static"
        elseif linkage == "both" then
            rawArgs[#rawArgs + 1] = "--enable-shared"
            rawArgs[#rawArgs + 1] = "--enable-static"
        end
        if opt.pic == true then
            rawArgs[#rawArgs + 1] = "--with-pic"
        elseif opt.pic == false then
            rawArgs[#rawArgs + 1] = "--without-pic"
        end
        local args = optionsMod.apply_args(rawArgs, opt)
        -- Shared triplet facts short-circuit AC_CHECK_* for EVERY
        -- autotools port; appended last so user global facts win.
        args = util.concat(args, require("gcpkg.triplet").autotools_args({
            cc = ctx.env.CC,
            cxx = ctx.env.CXX,
            cpp = ctx.env.CPP,
            lib_facts = cfg.lib_facts,
        }))
        local vars = util.merge(
            mopts.vars or {},
            type(cfg.vars) == "function" and cfg.vars(ctx) or cfg.vars or {},
            mopts.override_vars or {},
            opt.vars or {}
        )
        return autotools.all {
            src = srcDir,
            configure = cfg.configure and util.join(srcDir, cfg.configure) or nil,
            prefix = ctx.prefix,
            exec = ctx.exec,
            log = ctx.log,
            jobs = opt.jobs or cfg.jobs or ctx.jobs,
            env = withBuildTypeEnv(ctx.env, buildType, nil),
            args = args,
            vars = vars,
            targets = opt.targets or cfg.targets,
            install_target = opt.install_target or cfg.install_target or "install",
        }

    elseif kind == "make" then
        local make = require("gcpkg.build.make")
        local cfg = spec.make or {}
        local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                       or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
        local vars = util.merge(
            mopts.vars or {},
            type(cfg.vars) == "function" and cfg.vars(ctx) or cfg.vars or {},
            mopts.override_vars or {}
        )
        -- Hand-written Makefiles often hard-code CC=gcc, which would bypass
        -- our interceptor. Command-line make variables win over the file.
        if not vars.CC then
            vars.CC = ctx.compiler.wrapper_cc
        end
        if not vars.CXX then
            vars.CXX = ctx.compiler.wrapper_cxx
        end
        local rawTargets = opt.targets or (type(cfg.targets) == "function" and cfg.targets(ctx) or cfg.targets) or {}
        local targets = util.deepcopy(rawTargets)
        if cfg.pass_args ~= false then
            local allArgs = optionsMod.apply_args(featureArgs, opt)
            for _, a in ipairs(allArgs) do
                local k, v = tostring(a):match("^([%w_]+)=(.*)$")
                if k then
                    vars[k] = v
                else
                    targets[#targets + 1] = a
                end
            end
        end
        for k, v in pairs(opt.vars or {}) do
            vars[k] = v
        end
        local buildEnv = withBuildTypeEnv(ctx.env, buildType, opt.pic)
        make.run {
            cwd = srcDir, exec = ctx.exec, log = ctx.log,
            jobs = opt.jobs or cfg.jobs or ctx.jobs, env = buildEnv,
            vars = vars, targets = targets,
        }
        local installTarget = opt.install_target ~= nil and opt.install_target or cfg.install_target
        if installTarget and installTarget ~= "" then
            make.run {
                cwd = srcDir, exec = ctx.exec, log = ctx.log,
                jobs = opt.jobs or cfg.jobs or ctx.jobs, env = buildEnv,
                vars = vars, targets = { installTarget },
            }
        end
        return {}

    elseif kind == "gn" then
        local gn = require("gcpkg.build.gn")
        local cfg = spec.gn or {}
        local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                       or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
        local a = cfg.args
        if type(a) == "function" then a = a(ctx) end
        if type(a) == "string" then a = { a } end
        local rawArgs = util.concat(mopts.gn_args or {}, util.deepcopy(a or {}), featureArgs, mopts.override_gn_args or {})
        local args = optionsMod.apply_args(rawArgs, opt)
        return gn.all {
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

    elseif kind == "python" then
        local python = require("gcpkg.build.python")
        local cfg = spec.python or {}
        local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                       or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
        local rawArgs = util.concat(util.deepcopy(cfg.args or {}), featureArgs)
        local args = optionsMod.apply_args(rawArgs, opt)
        return python.all {
            src = srcDir, build_dir = ctx.build_dir, version = ctx.version,
            prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
            jobs = opt.jobs or ctx.jobs,
            env = ctx.env, mode = cfg.mode, python = cfg.python, args = args,
            no_isolation = cfg.no_isolation,
        }

    elseif kind == "cargo" then
        local cargo = require("gcpkg.build.cargo")
        local cfg = spec.cargo or {}
        local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                       or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
        local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), featureArgs, mopts.override_args or {})
        local args = optionsMod.apply_args(rawArgs, opt)
        return cargo.all {
            src = srcDir, build_dir = ctx.build_dir,
            prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
            env = ctx.env, args = args, build_type = buildType,
        }

    elseif kind == "go" then
        local goMod = require("gcpkg.build.go")
        local cfg = spec.go or {}
        local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                       or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
        local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), featureArgs, mopts.override_args or {})
        local args = optionsMod.apply_args(rawArgs, opt)
        return goMod.all {
            name = spec.name, src = srcDir, build_dir = ctx.build_dir,
            prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
            env = ctx.env, args = args, build_type = buildType,
            go = cfg.go, packages = cfg.packages, output = cfg.output,
            buildmode = cfg.buildmode, libname = cfg.libname, cgo = cfg.cgo,
        }

    elseif kind == "zig" then
        local zigMod = require("gcpkg.build.zig")
        local cfg = spec.zig or {}
        local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                       or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
        local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), featureArgs, mopts.override_args or {})
        local args = optionsMod.apply_args(rawArgs, opt)
        return zigMod.all {
            src = srcDir, build_dir = ctx.build_dir,
            prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
            env = ctx.env, args = args, build_type = buildType,
            zig = cfg.zig, step = cfg.step, optimize = cfg.optimize,
        }

    elseif kind == "npm" then
        local npmMod = require("gcpkg.build.npm")
        local cfg = spec.npm or {}
        local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                       or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
        local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), featureArgs, mopts.override_args or {})
        local args = optionsMod.apply_args(rawArgs, opt)
        return npmMod.all {
            name = spec.name, src = srcDir, build_dir = ctx.build_dir,
            prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
            env = ctx.env, args = args, npm = cfg.npm, mode = cfg.mode,
            package_name = cfg.package_name,
        }

    else
        error("unknown recipe kind '" .. tostring(kind) .. "'")
    end
end

function M.define(spec)
    local kind = spec.kind or "cmake"
    local portTable = {
        name = spec.name,
        version = spec.version,
        description = spec.description,
        license = spec.license,
        homepage = spec.homepage,
        source = spec.source,
        dependencies = spec.dependencies or {},
        exports = spec.exports,
        _recipe_kind = kind,
    }

    local generated = function(ctx)
        local featureArgs = ctx.feature_args()
        local opt = ctx.options or {}

        if spec.pre_build then
            spec.pre_build(ctx)
        end

        local result = run_kind(kind, spec, ctx, featureArgs) or {}

        if spec.post_install and opt.skip_post_install ~= true then
            spec.post_install(ctx)
        end

        local expSpec = type(spec.exports) == "function" and spec.exports(ctx) or spec.exports
        local exports = {
            includes = expand(ctx, expSpec and expSpec.includes),
            libdirs = expand(ctx, expSpec and expSpec.libdirs),
            libs = expand(ctx, expSpec and expSpec.libs),
            defines = expand(ctx, expSpec and expSpec.defines),
            link_flags = expand(ctx, expSpec and expSpec.link_flags),
            binaries = expand(ctx, expSpec and expSpec.binaries),
            compdb_files = util.concat(result.compdb_files or {},
                                       expSpec and expSpec.compdb_files or {}),
        }
        return exports
    end

    portTable.build = spec.build or generated
    return portTable
end

function M.cmake(spec)
    spec.kind = "cmake"
    return M.define(spec)
end

function M.meson(spec)
    spec.kind = "meson"
    return M.define(spec)
end

function M.autotools(spec)
    spec.kind = "autotools"
    return M.define(spec)
end

function M.make(spec)
    spec.kind = "make"
    return M.define(spec)
end

function M.gn(spec)
    spec.kind = "gn"
    return M.define(spec)
end

function M.python(spec)
    spec.kind = "python"
    return M.define(spec)
end

function M.cargo(spec)
    spec.kind = "cargo"
    return M.define(spec)
end

function M.go(spec)
    spec.kind = "go"
    return M.define(spec)
end

function M.zig(spec)
    spec.kind = "zig"
    return M.define(spec)
end

function M.npm(spec)
    spec.kind = "npm"
    return M.define(spec)
end

-- Meta / umbrella port: aggregates atomic component ports via `dependencies`
-- and `features.yaml` `requires:` with zero compilation overhead, forwarding
-- all transitive includes/libdirs/libs/defines/link_flags/binaries cleanly.
function M.meta(spec)
    spec.kind = "meta"
    spec.build = spec.build or function(ctx)
        local fs = require("gcpkg.fs")
        local bins = {}
        local members = {}
        for _, m in ipairs(ctx.all_dependencies or {}) do
            bins = util.concat(bins, m.binaries or {})
            if m.name then
                members[#members + 1] = tostring(m.name) .. "@" .. tostring(m.version or "0")
            end
        end
        local metaDir = util.join(ctx.prefix, "share", "gcpkg")
        fs.mkdirs(metaDir)
        fs.write(util.join(metaDir, (spec.name or ctx.name or "bundle") .. ".components"),
                 table.concat(util.uniq(members), "\n") .. "\n")
        local expSpec = type(spec.exports) == "function" and spec.exports(ctx) or (spec.exports or {})
        return {
            meta = true,
            includes = util.uniq(util.concat(ctx.includes or {}, expand(ctx, expSpec.includes))),
            libdirs = util.uniq(util.concat(ctx.libdirs or {}, expand(ctx, expSpec.libdirs))),
            libs = util.uniq(util.concat(ctx.libs or {}, expand(ctx, expSpec.libs))),
            defines = util.uniq(util.concat(ctx.defines or {}, expand(ctx, expSpec.defines))),
            link_flags = util.uniq(util.concat(ctx.link_flags or {}, expand(ctx, expSpec.link_flags))),
            binaries = util.uniq(util.concat(bins, expand(ctx, expSpec.binaries))),
            compdb_files = {},
        }
    end
    local pt = M.define(spec)
    pt._is_meta = true
    return pt
end

function M.auto(spec)
    spec.kind = "auto"
    return M.define(spec)
end

-- Header-only tarballs without upstream CMake install rules.
function M.header(spec)
    spec.kind = "header"
    spec.build = spec.build or function(ctx)
        local h = spec.header or {}
        local opt = ctx.options or {}
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        local hdrs = (h.headers and #h.headers > 0) and h.headers or spec.headers
        if hdrs and #hdrs > 0 then
            for _, entry in ipairs(hdrs) do
                local src = util.join(ctx.src, entry.src)
                local relDst = entry.dst
                if relDst then relDst = relDst:gsub("^include/", "") end
                local dst = relDst and util.join(incdir, relDst) or incdir
                fs.mkdirs(util.dirname(dst))
                ctx.exec({ "cp", "-a", src, dst }, { cwd = ctx.src, log = ctx.log })
            end
        elseif fs.isdir(util.join(ctx.src, "include")) then
            for _, entry in ipairs(fs.listdir(util.join(ctx.src, "include")) or {}) do
                ctx.exec({ "cp", "-a", util.join(ctx.src, "include", entry), incdir },
                         { cwd = ctx.src, log = ctx.log })
            end
        end
        for _, license in ipairs(h.license_files or {}) do
            local doc = util.join(ctx.prefix, "share", "doc", spec.name or "header")
            fs.mkdirs(doc)
            local lp = util.join(ctx.src, license)
            if fs.isfile(lp) or fs.isdir(lp) then
                ctx.exec({ "cp", "-a", lp, doc }, { cwd = ctx.src, log = ctx.log })
            end
        end
        if h.include and opt.skip_post_install ~= true then
            local cxx = h.cxx ~= false
            local probe = util.join(ctx.build_dir, cxx and "gcpkg_header_probe.cpp" or "gcpkg_header_probe.c")
            local lines = {}
            for _, prelude in ipairs(h.prelude or {}) do
                lines[#lines + 1] = "#include <" .. tostring(prelude) .. ">"
            end
            lines[#lines + 1] = "#include <" .. tostring(h.include) .. ">"
            lines[#lines + 1] = "int main(void) { return 0; }"
            fs.write(probe, table.concat(lines, "\n") .. "\n")
            local cc = require("gcpkg.build.cc")
            local flags = optionsMod.apply_args(h.flags or (cxx and { "-std=c++17" } or {}), opt)
            cc.compile {
                sources = { probe }, includes = { incdir },
                flags = flags,
                cwd = ctx.build_dir, outdir = util.join(ctx.build_dir, "obj"),
                compiler = cxx and ctx.compiler.wrapper_cxx or ctx.compiler.wrapper_cc,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = spec.name or "header",
            }
        end
        return {
            includes = { incdir }, libdirs = { libdir },
            libs = {}, binaries = {}, compdb_files = {},
        }
    end
    return M.define(spec)
end

return M
