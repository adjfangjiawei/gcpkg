-- Pure build procedure for picohttpparser--h2o (all static metadata & channels live in features.yaml).
-- Upstream has no CMakeLists.txt; supports [cc] (default, zero configure), [cmake], [static]/[shared],
-- full user ctx.options overrides, and declarative OS/foreign channels via recipe.define.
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
local function norm_ver(v)
    local s = tostring(v or "1.5"):gsub("^v", "")
    if s:match("^%d+%.%d+$") then return s .. ".0" end
    return s:match("(%d+%.%d+%.%d+)") or "1.5.0"
end

local function opt_flags_for(bt)
    local l = tostring(bt or "Release"):lower()
    if l == "debug" then return { "-O0", "-g" }
    elseif l == "relwithdebinfo" then return { "-O2", "-g" }
    elseif l == "minsizerel" then return { "-Os" }
    end
    return { "-O2" }
end

local function install_docs(ctx)
    local docDir = util.join(ctx.prefix, "share", "doc", "picohttpparser")
    for _, f in ipairs({ "LICENSE", "README.md" }) do
        local p = util.join(ctx.src, f)
        if fs.isfile(p) then
            fs.mkdirs(docDir)
            fs.write(util.join(docDir, f), fs.read(p))
        end
    end
end

local function write_exports(ctx, isShared, verStr)
    local libDir = util.join(ctx.prefix, "lib")
    local cmakeDir = util.join(libDir, "cmake", "picohttpparser")
    fs.mkdirs(cmakeDir)
    local soMajor = verStr:match("^(%d+)") or "1"
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and ("libpicohttpparser.so." .. verStr) or "libpicohttpparser.a"
    if isShared and not fs.isfile(util.join(libDir, libFile)) then
        libFile = "libpicohttpparser.so"
    end
    local sonameProp = isShared and string.format('\n    IMPORTED_SONAME "libpicohttpparser.so.%s"', soMajor) or ""

    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "picohttpparser",
        description = ctx.description or "Tiny, fast HTTP/1.x request/response parser in C",
        version = verStr,
        libs = { "picohttpparser" },
        cflags = "-I${includedir}",
    })

    fs.write(util.join(cmakeDir, "picohttpparserTargets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET picohttpparser::picohttpparser)
  add_library(picohttpparser::picohttpparser %s IMPORTED)
  set_target_properties(picohttpparser::picohttpparser PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"%s
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
  )
endif()
]], kind, libFile, sonameProp))

    fs.write(util.join(cmakeDir, "picohttpparserConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_PICOHTTPPARSER_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_PICOHTTPPARSER_LOADED TRUE)
  include("${CMAKE_CURRENT_LIST_DIR}/picohttpparserTargets.cmake")
endif()
]])

    fs.write(util.join(cmakeDir, "picohttpparserConfigVersion.cmake"), string.format([[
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

local function build_via_cc(ctx, isShared, verStr)
    local opt = ctx.options or {}
    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)

    local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
    local arBin = (ctx.compiler and ctx.compiler.ar) or (ctx.env and ctx.env.AR) or "ar"
    local soMajor = verStr:match("^(%d+)") or "1"
    local baseFlags = util.concat(opt_flags_for(ctx.build_type and ctx.build_type()), { "-std=c11" })
    if opt.pic ~= false then baseFlags[#baseFlags + 1] = "-fPIC" end
    if opt.cflags and tostring(opt.cflags) ~= "" then
        for tok in tostring(opt.cflags):gmatch("%S+") do baseFlags[#baseFlags + 1] = tok end
    end
    local cflags = optionsMod.apply_args(baseFlags, opt)

    local objs = cc.compile {
        sources = { util.join(ctx.src, "picohttpparser.c") },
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
        tag = "picohttpparser:c",
    }

    if isShared then
        local soName = "libpicohttpparser.so." .. verStr
        local soMaj = "libpicohttpparser.so." .. soMajor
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
        fs.symlink(soMaj, util.join(libDir, "libpicohttpparser.so"))
    else
        ctx.exec({ arBin, "rcs", util.join(libDir, "libpicohttpparser.a"), objs[1] },
                 { cwd = ctx.src, log = ctx.log, env = ctx.env })
    end

    fs.write(util.join(incDir, "picohttpparser.h"), assert(fs.read(util.join(ctx.src, "picohttpparser.h"))))
    install_docs(ctx)
    write_exports(ctx, isShared, verStr)
end

return recipe.define {
    kind = "cc",
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "picohttpparser" },
        binaries = {},
    },
    build = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local opt = ctx.options or {}
        local isShared = on["shared"] == true or ctx.linkage() == "shared"
        local verStr = norm_ver(ctx.version)
        atomic.check_version_range(ctx.name, verStr, "1.0.0", "2.99.99")
        local compdbFiles = {}

        if on["cmake"] then
            local soMajor = verStr:match("^(%d+)") or "1"
            fs.write(util.join(ctx.src, "CMakeLists.txt"), string.format([=[
cmake_minimum_required(VERSION 3.16)
project(picohttpparser LANGUAGES C VERSION %s)

include(GNUInstallDirs)
set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "$ORIGIN")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "@loader_path")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

option(BUILD_SHARED_LIBS "Build shared library" OFF)

add_library(picohttpparser picohttpparser.c)
add_library(picohttpparser::picohttpparser ALIAS picohttpparser)
set_target_properties(picohttpparser PROPERTIES VERSION ${PROJECT_VERSION} SOVERSION %s)
target_include_directories(picohttpparser PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
)
install(TARGETS picohttpparser
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)
install(FILES picohttpparser.h DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")
]=], verStr, soMajor))
            local cmake = ctx.build_rule("cmake")
            local defines = util.merge({
                BUILD_SHARED_LIBS = isShared and "ON" or "OFF",
                CMAKE_POSITION_INDEPENDENT_CODE = (opt.pic == false) and "OFF" or "ON",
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
            install_docs(ctx)
            write_exports(ctx, isShared, verStr)
        else
            build_via_cc(ctx, isShared, verStr)
        end

        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "picohttpparser" },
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
