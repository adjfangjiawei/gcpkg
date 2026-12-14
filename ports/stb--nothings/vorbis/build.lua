-- Pure build procedure for stb--nothings/vorbis (compiled pure-C libstb_vorbis + stb_vorbis.h wrapper).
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
local VER_STR = "1.22.0"
local SO_MAJOR = "1"

local function opt_flags_for(bt)
    local l = tostring(bt or "Release"):lower()
    if l == "debug" then return { "-O0", "-g" }
    elseif l == "relwithdebinfo" then return { "-O2", "-g" }
    elseif l == "minsizerel" then return { "-Os" }
    end
    return { "-O2" }
end

local function install_headers_and_license(ctx)
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(incDir)
    fs.write(util.join(incDir, "stb_vorbis.c"), assert(fs.read(util.join(ctx.src, "stb_vorbis.c"))))
    fs.write(util.join(incDir, "stb_vorbis.h"),
             "#ifndef STB_VORBIS_HEADER_ONLY\n#define STB_VORBIS_HEADER_ONLY\n#endif\n#include \"stb_vorbis.c\"\n")
    local lp = util.join(ctx.src, "LICENSE")
    if fs.isfile(lp) then
        local docDir = util.join(ctx.prefix, "share", "doc", "stb-vorbis")
        fs.mkdirs(docDir)
        fs.write(util.join(docDir, "LICENSE"), fs.read(lp))
    end
end

local function write_exports(ctx, isShared)
    local libDir = util.join(ctx.prefix, "lib")
    local cmakeDir = util.join(libDir, "cmake", "stb_vorbis")
    fs.mkdirs(cmakeDir)
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and ("libstb_vorbis.so." .. VER_STR) or "libstb_vorbis.a"
    if isShared and not fs.isfile(util.join(libDir, libFile)) then libFile = "libstb_vorbis.so" end
    local sonameProp = isShared and string.format('\n    IMPORTED_SONAME "libstb_vorbis.so.%s"', SO_MAJOR) or ""

    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "stb-vorbis",
        description = ctx.description or "Ogg Vorbis audio decoder in C",
        version = VER_STR,
        libs = { "stb_vorbis", "m" },
        cflags = "-I${includedir}",
    })

    fs.write(util.join(cmakeDir, "stb_vorbisTargets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET stb::vorbis)
  add_library(stb::vorbis %s IMPORTED)
  set_target_properties(stb::vorbis PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"%s
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
    INTERFACE_LINK_LIBRARIES "m"
  )
endif()
]], kind, libFile, sonameProp))

    fs.write(util.join(cmakeDir, "stb_vorbisConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_STB_VORBIS_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_STB_VORBIS_LOADED TRUE)
  include("${CMAKE_CURRENT_LIST_DIR}/stb_vorbisTargets.cmake")
endif()
]])

    fs.write(util.join(cmakeDir, "stb_vorbisConfigVersion.cmake"), string.format([[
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
        libs = { "stb_vorbis", "m" },
        binaries = {},
    },
    build = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local opt = ctx.options or {}
        local isShared = on["shared"] == true or ctx.linkage() == "shared"
        local libDir = util.join(ctx.prefix, "lib")
        fs.mkdirs(libDir)
        local compdbFiles = {}

        if on["cmake"] then
            fs.write(util.join(ctx.src, "CMakeLists.txt"), string.format([=[
cmake_minimum_required(VERSION 3.16)
project(stb_vorbis LANGUAGES C VERSION %s)
include(GNUInstallDirs)
set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "$ORIGIN")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
add_library(stb_vorbis stb_vorbis.c)
set_target_properties(stb_vorbis PROPERTIES VERSION ${PROJECT_VERSION} SOVERSION %s)
target_link_libraries(stb_vorbis PUBLIC m)
target_include_directories(stb_vorbis PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
)
install(TARGETS stb_vorbis
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)
]=], VER_STR, SO_MAJOR))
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
            local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
            local arBin = (ctx.compiler and ctx.compiler.ar) or (ctx.env and ctx.env.AR) or "ar"
            local baseFlags = util.concat(opt_flags_for(ctx.build_type and ctx.build_type()), { "-std=c11" })
            if opt.pic ~= false then baseFlags[#baseFlags + 1] = "-fPIC" end
            if opt.cflags and tostring(opt.cflags) ~= "" then
                for tok in tostring(opt.cflags):gmatch("%S+") do baseFlags[#baseFlags + 1] = tok end
            end
            local cflags = optionsMod.apply_args(baseFlags, opt)
            local objs = cc.compile {
                sources = { util.join(ctx.src, "stb_vorbis.c") },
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
                tag = "stb:vorbis",
            }
            if isShared then
                local soName = "libstb_vorbis.so." .. VER_STR
                local soMaj = "libstb_vorbis.so." .. SO_MAJOR
                cc.link {
                    objects = objs,
                    output = util.join(libDir, soName),
                    libs = { "m" },
                    flags = { "-shared", "-Wl,-soname," .. soMaj, "-Wl,-rpath,$ORIGIN" },
                    cxx = false,
                    cwd = ctx.src,
                    compiler = ccBin,
                    exec = ctx.exec,
                    log = ctx.log,
                }
                fs.symlink(soName, util.join(libDir, soMaj))
                fs.symlink(soMaj, util.join(libDir, "libstb_vorbis.so"))
            else
                ctx.exec({ arBin, "rcs", util.join(libDir, "libstb_vorbis.a"), objs[1] },
                         { cwd = ctx.src, log = ctx.log, env = ctx.env })
            end
        end

        install_headers_and_license(ctx)
        write_exports(ctx, isShared)
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { libDir },
            libs = { "stb_vorbis", "m" },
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
