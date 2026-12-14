-- Pure build procedure for lodepng--lvandeve/core (compiled C++ liblodepng).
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

local function install_license(ctx)
    local lp = util.join(ctx.src, "LICENSE")
    if fs.isfile(lp) then
        local docDir = util.join(ctx.prefix, "share", "doc", "lodepng")
        fs.mkdirs(docDir)
        fs.write(util.join(docDir, "LICENSE"), fs.read(lp))
    end
end

local function write_exports(ctx, isShared)
    local libDir = util.join(ctx.prefix, "lib")
    local cmakeDir = util.join(libDir, "cmake", "lodepng")
    fs.mkdirs(cmakeDir)
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and ("liblodepng.so." .. VER_STR) or "liblodepng.a"
    if isShared and not fs.isfile(util.join(libDir, libFile)) then
        libFile = "liblodepng.so"
    end
    local sonameProp = isShared and string.format('\n    IMPORTED_SONAME "liblodepng.so.%s"', SO_MAJOR) or ""
    local defs = ctx.defines or {}
    local cflags = { "-I${includedir}" }
    for _, d in ipairs(defs) do cflags[#cflags + 1] = "-D" .. tostring(d) end
    local defProp = #defs > 0 and ('\n    INTERFACE_COMPILE_DEFINITIONS "' .. table.concat(defs, ";") .. '"') or ""

    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "lodepng",
        description = ctx.description or "Zero-dependency PNG encoder and decoder",
        version = VER_STR,
        libs = { "lodepng" },
        cflags = table.concat(cflags, " "),
    })

    fs.write(util.join(cmakeDir, "lodepngTargets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET lodepng::lodepng)
  add_library(lodepng::lodepng %s IMPORTED)
  set_target_properties(lodepng::lodepng PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"%s
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"%s
  )
endif()
]], kind, libFile, sonameProp, defProp))

    fs.write(util.join(cmakeDir, "lodepngConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_LODEPNG_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_LODEPNG_LOADED TRUE)
  include("${CMAKE_CURRENT_LIST_DIR}/lodepngTargets.cmake")
endif()
]])

    fs.write(util.join(cmakeDir, "lodepngConfigVersion.cmake"), string.format([[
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

local function build_via_cc(ctx, isShared)
    local opt = ctx.options or {}
    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)

    local cxxBin = (ctx.compiler and ctx.compiler.cxx) or (ctx.env and ctx.env.CXX) or "clang++"
    local arBin = (ctx.compiler and ctx.compiler.ar) or (ctx.env and ctx.env.AR) or "ar"
    local baseFlags = util.concat(opt_flags_for(ctx.build_type and ctx.build_type()), { "-std=c++17" })
    if opt.pic ~= false then baseFlags[#baseFlags + 1] = "-fPIC" end
    if opt.cxxflags and tostring(opt.cxxflags) ~= "" then
        for tok in tostring(opt.cxxflags):gmatch("%S+") do baseFlags[#baseFlags + 1] = tok end
    end
    local flags = optionsMod.apply_args(baseFlags, opt)

    local objs = cc.compile {
        sources = { util.join(ctx.src, "lodepng.cpp") },
        includes = { ctx.src },
        defines = ctx.defines or {},
        flags = flags,
        cxx = true,
        outdir = util.join(ctx.build_dir, "cc_objs"),
        cwd = ctx.src,
        compiler = cxxBin,
        exec = ctx.exec,
        record = ctx.record,
        log = ctx.log,
        tag = "lodepng:core",
    }

    if isShared then
        local soName = "liblodepng.so." .. VER_STR
        local soMaj = "liblodepng.so." .. SO_MAJOR
        cc.link {
            objects = objs,
            output = util.join(libDir, soName),
            flags = { "-shared", "-Wl,-soname," .. soMaj, "-Wl,-rpath,$ORIGIN" },
            cxx = true,
            cwd = ctx.src,
            compiler = cxxBin,
            exec = ctx.exec,
            log = ctx.log,
        }
        fs.symlink(soName, util.join(libDir, soMaj))
        fs.symlink(soMaj, util.join(libDir, "liblodepng.so"))
    else
        ctx.exec({ arBin, "rcs", util.join(libDir, "liblodepng.a"), objs[1] },
                 { cwd = ctx.src, log = ctx.log, env = ctx.env })
    end

    fs.write(util.join(incDir, "lodepng.h"), assert(fs.read(util.join(ctx.src, "lodepng.h"))))
    install_license(ctx)
    write_exports(ctx, isShared)
end

return recipe.define {
    kind = "cc",
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lodepng" },
        binaries = {},
    },
    build = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local opt = ctx.options or {}
        local isShared = on["shared"] == true or ctx.linkage() == "shared"
        local compdbFiles = {}

        if on["cmake"] then
            local defs = ctx.defines or {}
            local defBlock = ""
            if #defs > 0 then
                defBlock = "target_compile_definitions(lodepng PUBLIC " .. table.concat(defs, " ") .. ")\n"
            end
            fs.write(util.join(ctx.src, "CMakeLists.txt"), string.format([=[
cmake_minimum_required(VERSION 3.16)
project(lodepng LANGUAGES CXX VERSION %s)
include(GNUInstallDirs)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "$ORIGIN")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "@loader_path")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
add_library(lodepng lodepng.cpp)
add_library(lodepng::lodepng ALIAS lodepng)
set_target_properties(lodepng PROPERTIES VERSION ${PROJECT_VERSION} SOVERSION %s)
%starget_include_directories(lodepng PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
)
install(TARGETS lodepng
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)
install(FILES lodepng.h DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")
]=], VER_STR, SO_MAJOR, defBlock))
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
            install_license(ctx)
            write_exports(ctx, isShared)
        else
            build_via_cc(ctx, isShared)
        end

        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "lodepng" },
            defines = ctx.defines or {},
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
