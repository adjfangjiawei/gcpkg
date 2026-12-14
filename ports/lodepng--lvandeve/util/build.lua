-- Pure build procedure for lodepng--lvandeve/util (compiled liblodepng_util linking lodepng--lvandeve/core).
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
local VER_STR = "1.0.0"
local SO_MAJOR = "1"

local function opt_flags_for(bt)
    local l = tostring(bt or "Release"):lower()
    if l == "debug" then return { "-O0", "-g" }
    elseif l == "relwithdebinfo" then return { "-O2", "-g" }
    elseif l == "minsizerel" then return { "-Os" }
    end
    return { "-O2" }
end

local function write_exports(ctx, isShared)
    local libDir = util.join(ctx.prefix, "lib")
    local cmakeDir = util.join(libDir, "cmake", "lodepng_util")
    fs.mkdirs(cmakeDir)
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and ("liblodepng_util.so." .. VER_STR) or "liblodepng_util.a"
    if isShared and not fs.isfile(util.join(libDir, libFile)) then
        libFile = "liblodepng_util.so"
    end
    local sonameProp = isShared and string.format('\n    IMPORTED_SONAME "liblodepng_util.so.%s"', SO_MAJOR) or ""
    local coreDep = assert(atomic.find_dep(ctx, "lodepng--lvandeve/core"), "missing lodepng--lvandeve/core")
    local coreKey = util.basename(coreDep.prefix)
    local coreCfg = util.join(coreDep.prefix, "lib", "cmake", "lodepng"):gsub("\\", "/")

    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "lodepng_util",
        description = ctx.description or "LodePNG auxiliary utilities",
        version = VER_STR,
        requires = { "lodepng" },
        libs = { "lodepng_util" },
        cflags = "-I${includedir}",
    })

    fs.write(util.join(cmakeDir, "lodepng_utilTargets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET lodepng::util)
  add_library(lodepng::util %s IMPORTED)
  set_target_properties(lodepng::util PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"%s
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
    INTERFACE_LINK_LIBRARIES "lodepng::lodepng"
  )
endif()
]], kind, libFile, sonameProp))

    fs.write(util.join(cmakeDir, "lodepng_utilConfig.cmake"), string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_LODEPNG_UTIL_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_LODEPNG_UTIL_LOADED TRUE)
  if(NOT TARGET lodepng::lodepng)
    find_package(lodepng CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/lodepng" "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)
  endif()
  include("${CMAKE_CURRENT_LIST_DIR}/lodepng_utilTargets.cmake")
endif()
]], coreKey, coreCfg))

    fs.write(util.join(cmakeDir, "lodepng_utilConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
]], VER_STR))
end

return recipe.define {
    kind = "cc",
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lodepng_util" },
        binaries = {},
    },
    build = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local opt = ctx.options or {}
        local isShared = on["shared"] == true or ctx.linkage() == "shared"
        local libDir = util.join(ctx.prefix, "lib")
        local incDir = util.join(ctx.prefix, "include")
        fs.mkdirs(libDir)
        fs.mkdirs(incDir)
        local compdbFiles = {}

        local rpathEntries = { "$ORIGIN" }
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.prefix and fs.isdir(util.join(d.prefix, "lib")) then
                rpathEntries[#rpathEntries + 1] = "$ORIGIN/../../" .. util.basename(d.prefix) .. "/lib"
            end
        end

        if on["cmake"] then
            local coreDep = assert(atomic.find_dep(ctx, "lodepng--lvandeve/core"), "missing lodepng--lvandeve/core")
            local coreCfg = util.join(coreDep.prefix, "lib", "cmake", "lodepng"):gsub("\\", "/")
            fs.write(util.join(ctx.src, "CMakeLists.txt"), string.format([=[
cmake_minimum_required(VERSION 3.16)
project(lodepng_util LANGUAGES CXX VERSION %s)
include(GNUInstallDirs)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
find_package(lodepng CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)
add_library(lodepng_util lodepng_util.cpp)
set_target_properties(lodepng_util PROPERTIES VERSION ${PROJECT_VERSION} SOVERSION %s)
target_link_libraries(lodepng_util PUBLIC lodepng::lodepng)
target_include_directories(lodepng_util PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
)
install(TARGETS lodepng_util
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)
install(FILES lodepng_util.h DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")
]=], VER_STR, table.concat(rpathEntries, ";"), coreCfg, SO_MAJOR))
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
        else
            local cxxBin = (ctx.compiler and ctx.compiler.cxx) or (ctx.env and ctx.env.CXX) or "clang++"
            local arBin = (ctx.compiler and ctx.compiler.ar) or (ctx.env and ctx.env.AR) or "ar"
            local baseFlags = util.concat(opt_flags_for(ctx.build_type and ctx.build_type()), { "-std=c++17" })
            if opt.pic ~= false then baseFlags[#baseFlags + 1] = "-fPIC" end
            if opt.cxxflags and tostring(opt.cxxflags) ~= "" then
                for tok in tostring(opt.cxxflags):gmatch("%S+") do baseFlags[#baseFlags + 1] = tok end
            end
            local flags = optionsMod.apply_args(baseFlags, opt)
            local objs = cc.compile {
                sources = { util.join(ctx.src, "lodepng_util.cpp") },
                includes = util.concat({ ctx.src }, ctx.includes or {}),
                defines = ctx.defines or {},
                flags = flags,
                cxx = true,
                outdir = util.join(ctx.build_dir, "cc_objs"),
                cwd = ctx.src,
                compiler = cxxBin,
                exec = ctx.exec,
                record = ctx.record,
                log = ctx.log,
                tag = "lodepng:util",
            }
            if isShared then
                local soName = "liblodepng_util.so." .. VER_STR
                local soMaj = "liblodepng_util.so." .. SO_MAJOR
                local lflags = { "-shared", "-Wl,-soname," .. soMaj }
                for _, rp in ipairs(rpathEntries) do lflags[#lflags + 1] = "-Wl,-rpath," .. rp end
                cc.link {
                    objects = objs,
                    output = util.join(libDir, soName),
                    libdirs = ctx.libdirs or {},
                    libs = ctx.libs or { "lodepng" },
                    flags = lflags,
                    cxx = true,
                    cwd = ctx.src,
                    compiler = cxxBin,
                    exec = ctx.exec,
                    log = ctx.log,
                }
                fs.symlink(soName, util.join(libDir, soMaj))
                fs.symlink(soMaj, util.join(libDir, "liblodepng_util.so"))
            else
                ctx.exec({ arBin, "rcs", util.join(libDir, "liblodepng_util.a"), objs[1] },
                         { cwd = ctx.src, log = ctx.log, env = ctx.env })
            end
            fs.write(util.join(incDir, "lodepng_util.h"), assert(fs.read(util.join(ctx.src, "lodepng_util.h"))))
        end

        write_exports(ctx, isShared)
        return {
            includes = { incDir },
            libdirs = { libDir },
            libs = { "lodepng_util" },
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
