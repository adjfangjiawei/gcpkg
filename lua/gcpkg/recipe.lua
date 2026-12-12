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
            local safePrefix = tostring(ctx.prefix):gsub("%%", "%%%%")
            local safeLibdir = tostring(autoLibDir(ctx)):gsub("%%", "%%%%")
            local s = tostring(item):gsub("@PREFIX@", safePrefix):gsub("@LIBDIR@", safeLibdir)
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
        local detected = auto.available(srcBase, ctx.ports)
        if detected and detected ~= "header" then
            return run_kind(detected, spec, ctx, featureArgs)
        end
        return auto.all {
            src = srcBase, build_dir = ctx.build_dir, prefix = ctx.prefix,
            exec = ctx.exec, log = ctx.log, jobs = opt.jobs or ctx.jobs,
            env = ctx.env, store = ctx.store, roots = ctx.ports,
        }
    end

    if kind == "autotools" then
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

    else
        -- Generic microkernel dispatch: ALL non-bootstrap build systems are
        -- extensible versioned tool ports declared in `build-systems.yaml`.
        -- Zero build-tool list is hardcoded in `lua/gcpkg/recipe.lua`.
        local buildRules = require("gcpkg.build_rules")
        if buildRules.spec_for(kind, ctx.ports) then
            local impl = ctx.build_rule(kind)
            local h = {
                feature_args = featureArgs,
                linkage = linkage,
                build_type = buildType,
                options = optionsMod,
                dependency_prefixes = dependencyPrefixes,
                with_build_type_env = withBuildTypeEnv,
            }
            if type(impl.run_recipe) == "function" then
                return impl.run_recipe(spec, ctx, h)
            end
            local cfg = spec[kind] or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                           or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), featureArgs, mopts.override_args or {})
            local args = optionsMod.apply_args(rawArgs, opt)
            return impl.all(util.merge(cfg, {
                name = spec.name, src = srcDir, build_dir = ctx.build_dir,
                prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
                jobs = opt.jobs or cfg.jobs or ctx.jobs, env = ctx.env,
                args = args, build_type = buildType, linkage = linkage,
            }))
        end
        error("unknown recipe kind '" .. tostring(kind) .. "' (not a bootstrap primitive and not declared in build-systems.yaml)")
    end
end

function M.define(spec)
    local kind = spec.kind or "auto"
    local portTable = {
        name = spec.name,
        version = spec.version,
        description = spec.description,
        license = spec.license,
        homepage = spec.homepage,
        source = spec.source,
        dependencies = spec.dependencies or {},
        exports = spec.exports,
        abi_surface = spec.abi_surface,
        compat_ring = spec.compat_ring,
        driver_binding = spec.driver_binding,
        compiler_policy = spec.compiler_policy,
        stdlib_support = spec.stdlib_support,
        scope = spec.scope,
        relocation_policy = spec.relocation_policy,
        system_libs = spec.system_libs,
        version_range = spec.version_range,
        channels = spec.channels,
        _recipe_kind = kind,
    }

    -- Generic declarative install-channel dispatch (`channels:` in features.yaml).
    -- Zero channel names are hardcoded here: OS & foreign channels are discovered
    -- dynamically from `ports/install-channels.yaml` via `gcpkg.channels`.
    local function try_channel_install(ctx)
        local chMap = portTable.channels or (ctx.meta and ctx.meta.channels)
        if type(chMap) ~= "table" or next(chMap) == nil then
            return nil
        end
        local on = ctx.features and ctx.features.enabled or {}
        local channels = require("gcpkg.channels")
        local osCh = channels.selected_os_feature(on, ctx.ports)
        local expSpec = type(spec.exports) == "function" and spec.exports(ctx) or (spec.exports or {})
        local defaultLibs = type(expSpec.libs) == "table" and expSpec.libs or {}
        if osCh then
            local res = channels.install_pkg(osCh, chMap, {
                store = ctx.store, roots = ctx.ports, ctx = ctx,
                exec = ctx.exec, log = ctx.log, env = ctx.env,
            })
            local pfx = res.prefix or "/usr"
            return {
                scope = "system",
                system_effects = res.system_effects or { tostring(osCh) .. ":" .. tostring(res.package or ctx.name or "pkg") },
                includes = { util.join(pfx, "include") },
                libdirs = { util.join(pfx, "lib") },
                libs = defaultLibs,
                binaries = {},
            }
        end
        local reg = channels.registry(ctx.ports)
        for _, chName in ipairs(util.keys(chMap)) do
            local pkgName = chMap[chName]
            if on[chName] == true and reg[chName] and reg[chName].kind == "foreign" then
                local m = channels.resolve(chName, pkgName, {
                    store = ctx.store, ports = ctx.ports, log = ctx.log, env = ctx.env, ctx = ctx,
                })
                return {
                    scope = "system",
                    system_effects = { tostring(chName) .. ":" .. tostring(pkgName) },
                    includes = m.includes or {},
                    libdirs = m.libdirs or {},
                    libs = (m.libs and #m.libs > 0) and m.libs or defaultLibs,
                    binaries = m.binaries or {},
                }
            end
        end
        return nil
    end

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

    local innerBuild = spec.build or generated
    portTable.build = function(ctx)
        local chRes = try_channel_install(ctx)
        if chRes then
            return chRes
        end
        return innerBuild(ctx)
    end
    return portTable
end

-- Bootstrap recipe constructors; ALL other build-system constructors
-- (`recipe.cmake`, `recipe.meson`, `recipe.gn`, `recipe.bazel`, ...) are
-- provided dynamically by the metatable below via `ports/build-systems.yaml`.
function M.autotools(spec)
    spec.kind = "autotools"
    return M.define(spec)
end

function M.make(spec)
    spec.kind = "make"
    return M.define(spec)
end

setmetatable(M, {
    __index = function(_, kind)
        if type(kind) ~= "string" or kind:sub(1, 1) == "_" then
            return nil
        end
        return function(spec)
            spec = spec or {}
            spec.kind = kind
            return M.define(spec)
        end
    end,
})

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
        fs.write(util.join(metaDir, (ctx.name or spec.name or "bundle"):gsub("/", "__") .. ".components"),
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
        local portName = ctx.name or spec.name or "header"
        local ver = ctx.version or spec.version or "0.0.0"
        local slug = portName:gsub("%-%-[^/]+", ""):gsub("/", "-")
        local atomic = require("gcpkg.atomic")
        if ctx.version_range then
            local lo, hi = tostring(ctx.version_range):match("^(%d+%.[^%.]+%.?[^%.]*)%.%.(%d+%.[^%.]+%.?[^%.]*)$")
            if lo and hi and tostring(ver):match("^v?%d+") then
                atomic.check_version_range(portName, tostring(ver):gsub("^v", ""), lo, hi)
            end
        end
        for _, license in ipairs(h.license_files or {}) do
            local doc = util.join(ctx.prefix, "share", "doc", slug)
            fs.mkdirs(doc)
            local lp = util.join(ctx.src, license)
            if fs.isfile(lp) or fs.isdir(lp) then
                ctx.exec({ "cp", "-a", lp, doc }, { cwd = ctx.src, log = ctx.log })
            end
        end
        local hdrDefines = util.uniq(util.concat(
            ctx.defines or {},
            expand(ctx, (type(spec.exports) == "table" and spec.exports.defines) or nil)
        ))
        local probeIncludes = util.uniq(util.concat({ incdir }, ctx.includes or {}))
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
            local stdOpt = ctx.option and ctx.option("cxx_standard", nil) or nil
            local stdStr = stdOpt ~= nil and tostring(stdOpt):gsub("%.0+$", "") or "17"
            local defaultFlags = cxx and { "-std=c++" .. stdStr } or { "-std=c11" }
            local flags = optionsMod.apply_args(h.flags or defaultFlags, opt)
            cc.compile {
                sources = { probe }, includes = probeIncludes,
                defines = hdrDefines,
                flags = flags,
                cwd = ctx.build_dir, outdir = util.join(ctx.build_dir, "obj"),
                compiler = cxx and ctx.compiler.wrapper_cxx or ctx.compiler.wrapper_cc,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = portName,
            }
        end
        -- Auto-emit relocatable pkg-config (.pc) & CMake Config (<pkg>::<tgt>)
        -- so every header-only port natively supports CMake/Meson/Shell consumers,
        -- including transitive C/C++ runtime deps (e.g., header-only wrappers).
        local pcName = h.pc_name or slug
        local cleanVer = tostring(ver):match("(%d+%.%d+%.?%d*)") or "0.1.0"
        local depIncs = ctx.includes or {}
        local depLibdirs = ctx.libdirs or {}
        local expLibs = (type(spec.exports) == "table" and type(spec.exports.libs) == "table") and spec.exports.libs or {}
        local depLibs = util.uniq(util.concat(ctx.libs or {}, expLibs))
        local pcCflags = { "-I${includedir}" }
        for _, di in ipairs(depIncs) do
            if di ~= incdir then pcCflags[#pcCflags + 1] = "-I" .. tostring(di) end
        end
        for _, d in ipairs(hdrDefines) do
            pcCflags[#pcCflags + 1] = "-D" .. tostring(d)
        end
        local pcCflagsStr = table.concat(pcCflags, " ")
        local pcLibdirs = {}
        for _, dl in ipairs(depLibdirs) do
            if dl ~= libdir then pcLibdirs[#pcLibdirs + 1] = tostring(dl) end
        end
        local function emitHeaderPc(name)
            local pcFile = util.join(libdir, "pkgconfig", name .. ".pc")
            if fs.isfile(pcFile) then return end
            atomic.write_pkgconfig({
                prefix = ctx.prefix,
                name = name,
                description = ctx.description or ("Header-only library " .. slug),
                version = cleanVer,
                no_self_libdir = true,
                libdirs = pcLibdirs,
                libs = depLibs,
                cflags = pcCflagsStr,
            })
        end
        emitHeaderPc(pcName)
        if pcName ~= slug then emitHeaderPc(slug) end

        -- Build relocatable CMake INTERFACE properties (converting sibling store paths to ${_IMPORT_PREFIX}/..).
        local storePrefixDir = util.dirname(ctx.prefix)
        local function relocPath(p)
            local sp = tostring(p):gsub("\\", "/")
            local base = tostring(storePrefixDir):gsub("\\", "/") .. "/"
            if sp:sub(1, #base) == base then
                return "${_IMPORT_PREFIX}/../" .. sp:sub(#base + 1)
            end
            return sp
        end
        local cmIncs = { "${_IMPORT_PREFIX}/include" }
        for _, di in ipairs(depIncs) do
            if di ~= incdir then cmIncs[#cmIncs + 1] = relocPath(di) end
        end
        local cmIncProp = table.concat(cmIncs, ";")
        local cmExtraProps = ""
        if #hdrDefines > 0 then
            cmExtraProps = cmExtraProps .. "\n      INTERFACE_COMPILE_DEFINITIONS \"" .. table.concat(hdrDefines, ";") .. "\""
        end
        if #depLibdirs > 0 then
            local cmDirs = {}
            for _, dl in ipairs(depLibdirs) do cmDirs[#cmDirs + 1] = relocPath(dl) end
            cmExtraProps = cmExtraProps .. "\n      INTERFACE_LINK_DIRECTORIES \"" .. table.concat(cmDirs, ";") .. "\""
        end
        if #depLibs > 0 then
            cmExtraProps = cmExtraProps .. "\n      INTERFACE_LINK_LIBRARIES \"" .. table.concat(depLibs, ";") .. "\""
        end
        local function writeHeaderCmake(pkgName, targetName, aliasTarget)
            local cmakeDir = util.join(libdir, "cmake", pkgName)
            local cmakeCfg = util.join(cmakeDir, pkgName .. "Config.cmake")
            if fs.isfile(cmakeCfg) then return end
            fs.mkdirs(cmakeDir)
            local guard = "_GCPKG_" .. pkgName:upper():gsub("[^A-Z0-9]", "_") .. "_LOADED"
            local aliasBlock = ""
            if aliasTarget and aliasTarget ~= targetName then
                aliasBlock = string.format([[
  if(NOT TARGET %s)
    add_library(%s INTERFACE IMPORTED)
    set_target_properties(%s PROPERTIES
      INTERFACE_INCLUDE_DIRECTORIES "%s"%s
    )
  endif()
]], aliasTarget, aliasTarget, aliasTarget, cmIncProp, cmExtraProps)
            end
            fs.write(cmakeCfg, string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY %s)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY %s TRUE)
  get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
  get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
  get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
  get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
  if(NOT TARGET %s)
    add_library(%s INTERFACE IMPORTED)
    set_target_properties(%s PROPERTIES
      INTERFACE_INCLUDE_DIRECTORIES "%s"%s
    )
  endif()
%sendif()
]], guard, guard, targetName, targetName, targetName, cmIncProp, cmExtraProps, aliasBlock))
            fs.write(util.join(cmakeDir, pkgName .. "ConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
]], cleanVer))
        end
        local cmPkg = h.cmake_package or slug
        local cmTgt = h.cmake_target or (cmPkg .. "::" .. cmPkg)
        writeHeaderCmake(cmPkg, cmTgt, slug .. "::" .. slug)
        if cmPkg ~= slug then
            writeHeaderCmake(slug, slug .. "::" .. slug, cmTgt)
        end
        return {
            includes = util.uniq(util.concat({ incdir }, depIncs)),
            libdirs = util.uniq(util.concat({ libdir }, depLibdirs)),
            libs = util.uniq(depLibs),
            defines = hdrDefines,
            link_flags = util.uniq(ctx.link_flags or {}),
            binaries = {},
            compdb_files = {},
        }
    end
    return M.define(spec)
end

return M
