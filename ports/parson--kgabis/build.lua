-- Pure build procedure for parson--kgabis (all static metadata & channels live in features.yaml).
-- Supports [cc] (default, zero configure), [cmake] (upstream CMakeLists.txt), [meson] (upstream meson.build),
-- [static]/[shared], full user ctx.options overrides, and declarative OS/foreign channels via recipe.define.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local optionsMod = ctx.use("plugins/recipe").options
        local fs = ctx.fs
        local atomic = ctx.use("plugins/recipe").atomic
        local cc = (ctx.has and ctx.has("plugins/systems/cc")) and ctx.use("plugins/systems/cc") or nil
        local _spec = (function()
local function detect_ver(srcRoot)
    local h = fs.read(util.join(srcRoot, "parson.h")) or ""
    local maj = h:match("#define%s+PARSON_VERSION_MAJOR%s+(%d+)")
    local min = h:match("#define%s+PARSON_VERSION_MINOR%s+(%d+)")
    local pat = h:match("#define%s+PARSON_VERSION_PATCH%s+(%d+)")
    if maj and min and pat then return maj .. "." .. min .. "." .. pat, maj end
    return "1.5.4", "1"
end

local function opt_flags_for(bt)
    local l = tostring(bt or "Release"):lower()
    if l == "debug" then return { "-O0", "-g" }
    elseif l == "relwithdebinfo" then return { "-O2", "-g" }
    elseif l == "minsizerel" then return { "-Os" }
    end
    return { "-O2" }
end

local function meson_bt(bt)
    local l = tostring(bt or "Release"):lower()
    if l == "debug" then return "debug"
    elseif l == "relwithdebinfo" then return "debugoptimized"
    elseif l == "minsizerel" then return "minsize"
    end
    return "release"
end

local function install_license(ctx)
    local lp = util.join(ctx.src, "LICENSE")
    if fs.isfile(lp) then
        local docDir = util.join(ctx.prefix, "share", "doc", "parson")
        fs.mkdirs(docDir)
        fs.write(util.join(docDir, "LICENSE"), fs.read(lp))
    end
end

local function write_version_file(cmakeDir, verStr)
    fs.write(util.join(cmakeDir, "parsonConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
]], verStr))
end

local function write_pkgconfig_if_missing(ctx, verStr)
    local pcPath = util.join(ctx.prefix, "lib", "pkgconfig", "parson.pc")
    if not fs.isfile(pcPath) then
        atomic.write_pkgconfig({
            prefix = ctx.prefix,
            name = "parson",
            description = ctx.description or "Lightweight JSON library written in C",
            version = verStr,
            libs = { "parson" },
            cflags = "-I${includedir}",
        })
    end
end

local function write_cmake_exports(ctx, isShared, verStr, soMajor)
    local libDir = util.join(ctx.prefix, "lib")
    local cmakeDir = util.join(libDir, "cmake", "parson")
    fs.mkdirs(cmakeDir)
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and ("libparson.so." .. verStr) or "libparson.a"
    if isShared and not fs.isfile(util.join(libDir, libFile)) then
        libFile = "libparson.so"
    end
    local sonameProp = isShared and string.format('\n    IMPORTED_SONAME "libparson.so.%s"', soMajor) or ""

    fs.write(util.join(cmakeDir, "parsonTargets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET parson::parson)
  add_library(parson::parson %s IMPORTED)
  set_target_properties(parson::parson PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"%s
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
  )
endif()
]], kind, libFile, sonameProp))

    fs.write(util.join(cmakeDir, "parsonConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_PARSON_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_PARSON_LOADED TRUE)
  include("${CMAKE_CURRENT_LIST_DIR}/parsonTargets.cmake")
endif()
]])
    write_version_file(cmakeDir, verStr)
end

local function build_via_cc(ctx, isShared, verStr, soMajor)
    local opt = ctx.options or {}
    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)

    local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
    local arBin = (ctx.compiler and ctx.compiler.ar) or (ctx.env and ctx.env.AR) or "ar"
    local baseFlags = util.concat(opt_flags_for(ctx.build_type and ctx.build_type()), { "-std=c11" })
    if opt.pic ~= false then baseFlags[#baseFlags + 1] = "-fPIC" end
    if opt.cflags and tostring(opt.cflags) ~= "" then
        for tok in tostring(opt.cflags):gmatch("%S+") do baseFlags[#baseFlags + 1] = tok end
    end
    local cflags = optionsMod.apply_args(baseFlags, opt)

    local objs = cc.compile {
        sources = { util.join(ctx.src, "parson.c") },
        includes = { ctx.src },
        defines = ctx.defines or {},
        flags = cflags,
        cxx = false,
        outdir = util.join(ctx.build_dir, "cc_objs"),
        cwd = ctx.src,
        compiler = ccBin,
        exec = ctx.exec,
        record = ctx.record,
        log = ctx.log,
        tag = "parson:c",
    }

    if isShared then
        local soName = "libparson.so." .. verStr
        local soMaj = "libparson.so." .. soMajor
        cc.link {
            objects = objs,
            output = util.join(libDir, soName),
            flags = { "-shared", "-Wl,-soname," .. soMaj, "-Wl,-rpath,$ORIGIN" },
            cxx = false,
            cwd = ctx.src,
            compiler = ccBin,
            exec = ctx.exec,
            log = ctx.log,
        }
        fs.symlink(soName, util.join(libDir, soMaj))
        fs.symlink(soMaj, util.join(libDir, "libparson.so"))
    else
        ctx.exec({ arBin, "rcs", util.join(libDir, "libparson.a"), objs[1] },
                 { cwd = ctx.src, log = ctx.log, env = ctx.env })
    end

    fs.write(util.join(incDir, "parson.h"), assert(fs.read(util.join(ctx.src, "parson.h"))))
    install_license(ctx)
    write_pkgconfig_if_missing(ctx, verStr)
    write_cmake_exports(ctx, isShared, verStr, soMajor)
    return {}
end

return recipe.define {
    kind = "cc",
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "parson" },
        binaries = {},
    },
    build = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local opt = ctx.options or {}
        local isShared = on["shared"] == true or ctx.linkage() == "shared"
        local verStr, soMajor = detect_ver(ctx.src)
        local compdbFiles = {}

        if on["cmake"] then
            -- Use official upstream CMakeLists.txt directly (no overwriting).
            local cmake = ctx.build_rule("cmake")
            local defines = util.merge({
                BUILD_SHARED_LIBS = isShared and "ON" or "OFF",
                CMAKE_POSITION_INDEPENDENT_CODE = (opt.pic == false) and "OFF" or "ON",
                CMAKE_INSTALL_RPATH = "$ORIGIN",
                CMAKE_INSTALL_RPATH_USE_LINK_PATH = "OFF",
                CMAKE_BUILD_RPATH_USE_ORIGIN = "ON",
            }, opt.defines or {})
            for _, k in ipairs(opt.remove_defines or {}) do defines[tostring(k)] = nil end
            local r = cmake.all {
                name = ctx.name,
                src = ctx.src,
                build_dir = ctx.build_dir,
                prefix = ctx.prefix,
                generator = opt.generator or "Ninja",
                build_type = (ctx.build_type and ctx.build_type()) or "Release",
                defines = defines,
                args = optionsMod.apply_args(ctx.feature_args(), opt),
                build_args = opt.build_args or {},
                exec = ctx.exec,
                log = ctx.log,
                jobs = opt.jobs or ctx.jobs,
                env = ctx.env,
            }
            compdbFiles = (r and r.compdb_files) or {}
            install_license(ctx)
            write_pkgconfig_if_missing(ctx, verStr)
            write_version_file(util.join(ctx.prefix, "lib", "cmake", "parson"), verStr)
        elseif on["meson"] then
            -- Use official upstream meson.build directly (already emits parson.pc).
            local meson = ctx.build_rule("meson")
            local mopts = util.merge({
                default_library = isShared and "shared" or "static",
                b_pic = (opt.pic == false) and "false" or "true",
            }, opt.options or {})
            for _, k in ipairs(opt.remove_options or {}) do mopts[tostring(k)] = nil end
            local r = meson.all {
                name = ctx.name,
                src = ctx.src,
                build_dir = ctx.build_dir,
                prefix = ctx.prefix,
                buildtype = meson_bt(ctx.build_type and ctx.build_type()),
                options = mopts,
                args = optionsMod.apply_args(ctx.feature_args(), opt),
                build_args = opt.build_args or {},
                exec = ctx.exec,
                log = ctx.log,
                jobs = opt.jobs or ctx.jobs,
                env = ctx.env,
            }
            compdbFiles = (r and r.compdb_files) or {}
            install_license(ctx)
            write_pkgconfig_if_missing(ctx, verStr)
            write_cmake_exports(ctx, isShared, verStr, soMajor)
        else
            build_via_cc(ctx, isShared, verStr, soMajor)
        end

        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "parson" },
            binaries = {},
            compdb_files = compdbFiles,
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
