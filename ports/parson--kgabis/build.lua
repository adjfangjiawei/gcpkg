-- Pure build procedure for parson--kgabis (compiled pure-C libparson; all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local atomic = require("gcpkg.atomic")
local cc = require("gcpkg.build.cc")

local function detect_ver(srcRoot)
    local h = fs.read(util.join(srcRoot, "parson.h")) or ""
    local maj = h:match("#define%s+PARSON_VERSION_MAJOR%s+(%d+)")
    local min = h:match("#define%s+PARSON_VERSION_MINOR%s+(%d+)")
    local pat = h:match("#define%s+PARSON_VERSION_PATCH%s+(%d+)")
    if maj and min and pat then return maj .. "." .. min .. "." .. pat end
    return "1.5.3"
end

local function write_exports(ctx, isShared, verStr)
    local libDir = util.join(ctx.prefix, "lib")
    local cmakeDir = util.join(libDir, "cmake", "parson")
    fs.mkdirs(cmakeDir)
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and "libparson.so" or "libparson.a"

    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "parson",
        description = ctx.description or "Lightweight JSON library written in C",
        version = verStr,
        libs = { "parson" },
        cflags = "-I${includedir}",
    })

    fs.write(util.join(cmakeDir, "parsonTargets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET parson::parson)
  add_library(parson::parson %s IMPORTED)
  set_target_properties(parson::parson PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
  )
endif()
]], kind, libFile))

    fs.write(util.join(cmakeDir, "parsonConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_PARSON_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_PARSON_LOADED TRUE)
  include("${CMAKE_CURRENT_LIST_DIR}/parsonTargets.cmake")
endif()
]])

    fs.write(util.join(cmakeDir, "parsonConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
set(PACKAGE_VERSION_COMPATIBLE TRUE)
set(PACKAGE_VERSION_EXACT FALSE)
]], verStr))
end

local function build_via_cc(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    local isShared = on["shared"] == true
    local verStr = detect_ver(ctx.src)
    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    local docDir = util.join(ctx.prefix, "share", "doc", "parson")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)
    fs.mkdirs(docDir)

    local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
    local arBin = gcpkg.have("llvm-ar") and "llvm-ar" or "ar"

    local objs = cc.compile {
        sources = { util.join(ctx.src, "parson.c") },
        includes = { ctx.src },
        flags = { "-O2", "-fPIC", "-std=c11" },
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
        cc.link {
            objects = objs,
            output = util.join(libDir, soName),
            flags = { "-shared", "-Wl,-soname,libparson.so.1", "-Wl,-rpath,$ORIGIN" },
            cxx = false,
            cwd = ctx.src,
            compiler = ccBin,
            exec = ctx.exec,
            log = ctx.log,
        }
        fs.symlink(soName, util.join(libDir, "libparson.so.1"))
        fs.symlink("libparson.so.1", util.join(libDir, "libparson.so"))
    else
        ctx.exec({ arBin, "rcs", util.join(libDir, "libparson.a"), objs[1] }, { cwd = ctx.src, log = ctx.log })
    end

    fs.write(util.join(incDir, "parson.h"), assert(fs.read(util.join(ctx.src, "parson.h"))))
    if fs.isfile(util.join(ctx.src, "LICENSE")) then
        fs.write(util.join(docDir, "LICENSE"), fs.read(util.join(ctx.src, "LICENSE")))
    end
    write_exports(ctx, isShared, verStr)

    return {
        includes = { incDir },
        libdirs = { libDir },
        libs = { "parson" },
        binaries = {},
    }
end

local portDef = recipe.cmake {
    pre_build = function(ctx)
        local verStr = detect_ver(ctx.src)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), string.format([=[
cmake_minimum_required(VERSION 3.16)
project(parson LANGUAGES C VERSION %s)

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

add_library(parson parson.c)
add_library(parson::parson ALIAS parson)
set_target_properties(parson PROPERTIES VERSION ${PROJECT_VERSION} SOVERSION 1)
target_include_directories(parson PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
)
install(TARGETS parson
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)
install(FILES parson.h DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")
]=], verStr))
    end,
    post_install = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        write_exports(ctx, on["shared"] == true, detect_ver(ctx.src))
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "parson" },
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
