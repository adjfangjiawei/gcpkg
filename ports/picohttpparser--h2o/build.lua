-- Pure build procedure for picohttpparser--h2o (compiled pure-C libpicohttpparser; all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local atomic = require("gcpkg.atomic")
local cc = require("gcpkg.build.cc")

local function norm_ver(v)
    local s = tostring(v or "1.5"):gsub("^v", "")
    if s:match("^%d+%.%d+$") then return s .. ".0" end
    return s:match("(%d+%.%d+%.%d+)") or "1.5.0"
end

local function write_exports(ctx, isShared, verStr)
    local libDir = util.join(ctx.prefix, "lib")
    local cmakeDir = util.join(libDir, "cmake", "picohttpparser")
    fs.mkdirs(cmakeDir)
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and "libpicohttpparser.so" or "libpicohttpparser.a"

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
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
  )
endif()
]], kind, libFile))

    fs.write(util.join(cmakeDir, "picohttpparserConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_PICOHTTPPARSER_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_PICOHTTPPARSER_LOADED TRUE)
  include("${CMAKE_CURRENT_LIST_DIR}/picohttpparserTargets.cmake")
endif()
]])

    fs.write(util.join(cmakeDir, "picohttpparserConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
set(PACKAGE_VERSION_COMPATIBLE TRUE)
set(PACKAGE_VERSION_EXACT FALSE)
]], verStr))
end

local function build_via_cc(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    local isShared = on["shared"] == true
    local verStr = norm_ver(ctx.version)
    atomic.check_version_range(ctx.name, verStr, "1.0.0", "2.99.99")

    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    local docDir = util.join(ctx.prefix, "share", "doc", "picohttpparser")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)
    fs.mkdirs(docDir)

    local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
    local arBin = gcpkg.have("llvm-ar") and "llvm-ar" or "ar"

    local objs = cc.compile {
        sources = { util.join(ctx.src, "picohttpparser.c") },
        includes = { ctx.src },
        flags = { "-O2", "-fPIC", "-std=c11" },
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
        cc.link {
            objects = objs,
            output = util.join(libDir, soName),
            flags = { "-shared", "-Wl,-soname,libpicohttpparser.so.1", "-Wl,-rpath,$ORIGIN" },
            cxx = false,
            cwd = ctx.src,
            compiler = ccBin,
            exec = ctx.exec,
            log = ctx.log,
        }
        fs.symlink(soName, util.join(libDir, "libpicohttpparser.so.1"))
        fs.symlink("libpicohttpparser.so.1", util.join(libDir, "libpicohttpparser.so"))
    else
        ctx.exec({ arBin, "rcs", util.join(libDir, "libpicohttpparser.a"), objs[1] }, { cwd = ctx.src, log = ctx.log })
    end

    fs.write(util.join(incDir, "picohttpparser.h"), assert(fs.read(util.join(ctx.src, "picohttpparser.h"))))
    if fs.isfile(util.join(ctx.src, "README.md")) then
        fs.write(util.join(docDir, "README.md"), fs.read(util.join(ctx.src, "README.md")))
    end
    write_exports(ctx, isShared, verStr)

    return {
        includes = { incDir },
        libdirs = { libDir },
        libs = { "picohttpparser" },
        binaries = {},
    }
end

local portDef = recipe.cmake {
    pre_build = function(ctx)
        local verStr = norm_ver(ctx.version)
        atomic.check_version_range(ctx.name, verStr, "1.0.0", "2.99.99")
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
set_target_properties(picohttpparser PROPERTIES VERSION ${PROJECT_VERSION} SOVERSION 1)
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
]=], verStr))
    end,
    post_install = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        write_exports(ctx, on["shared"] == true, norm_ver(ctx.version))
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "picohttpparser" },
        binaries = {},
    },
}

local baseBuild = portDef.build
portDef.build = function(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    if on["cc"] and not on["cmake"] and not on["vcpkg"] then
        return build_via_cc(ctx)
    end
    return baseBuild(ctx)
end

return portDef
