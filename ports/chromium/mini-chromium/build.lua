-- Pure build procedure for chromium/mini-chromium.
-- All static metadata (version, license, homepage, description, abi_surface, source, dependencies) lives in features.yaml.
local util = require("gcpkg.util")

-- Dynamically discover POSIX/Linux base/*.cc sources (resilient to upstream file additions/moves).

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
        local fs = ctx.fs
        local atomic = ctx.use("plugins/recipe").atomic
        local cc = (ctx.has and ctx.has("plugins/systems/cc")) and ctx.use("plugins/systems/cc") or nil
        local _spec = (function()
local function collect_posix_sources(srcRoot)
    local baseDir = util.join(srcRoot, "base")
    local raw = atomic.collect_files(baseDir, { "%.cc$" }, {
        "_test%.cc$", "_unittest%.cc$",
        "_win%.cc$", "_mac%.cc$", "_apple%.cc$", "_ios%.cc$", "_fuchsia%.cc$", "_android%.cc$",
        "/win/", "/mac/", "/apple/", "/ios/", "/fuchsia/", "/android/",
    })
    local out = {}
    for _, f in ipairs(raw) do
        local rel = f:sub(#srcRoot + 2):gsub("\\", "/")
        out[#out + 1] = rel
    end
    table.sort(out)
    return out
end

local function write_cmake_config(ctx, isShared)
    local libDir = util.join(ctx.prefix, "lib")
    local cmakeDir = util.join(libDir, "cmake", "MiniChromium")
    fs.mkdirs(cmakeDir)
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and "libmini_chromium_base.so" or "libmini_chromium_base.a"

    fs.write(util.join(cmakeDir, "MiniChromiumTargets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET MiniChromium::base)
  add_library(MiniChromium::base %s IMPORTED)
  set_target_properties(MiniChromium::base PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
    INTERFACE_LINK_LIBRARIES "pthread"
    INTERFACE_COMPILE_FEATURES "cxx_std_20"
  )
endif()
]], kind, libFile))

    fs.write(util.join(cmakeDir, "MiniChromiumConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_MINICHROMIUM_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_MINICHROMIUM_LOADED TRUE)
  include("${CMAKE_CURRENT_LIST_DIR}/MiniChromiumTargets.cmake")
endif()
]])

    fs.write(util.join(cmakeDir, "MiniChromiumConfigVersion.cmake"), [[
set(PACKAGE_VERSION "0.1.0")
set(PACKAGE_VERSION_COMPATIBLE TRUE)
set(PACKAGE_VERSION_EXACT FALSE)
]])
end

-- Zero-CMake direct Clang+LLD build mode (`[cc]` feature).
local function build_via_cc(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    local isShared = on["shared"] == true
    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)

    local relSrcs = collect_posix_sources(ctx.src)
    assert(#relSrcs > 0, "gcpkg: chromium/mini-chromium[cc]: no source files discovered under base/")
    local absSrcs = {}
    for _, r in ipairs(relSrcs) do absSrcs[#absSrcs + 1] = util.join(ctx.src, r) end

    local cxxBin = (ctx.compiler and ctx.compiler.cxx) or (ctx.env and ctx.env.CXX) or "clang++"
    local arBin = (ctx.compiler and ctx.compiler.ar) or (ctx.env and ctx.env.AR) or "ar"

    local objs = cc.compile {
        sources = absSrcs,
        includes = { ctx.src },
        flags = { "-O2", "-fPIC", "-std=c++20" },
        cxx = true,
        outdir = util.join(ctx.build_dir, "cc_objs"),
        cwd = ctx.src,
        compiler = cxxBin,
        jobs = ctx.jobs,
        exec = ctx.exec,
        record = ctx.record,
        log = ctx.log,
        tag = "mini-chromium:cxx",
    }

    if isShared then
        local soName = "libmini_chromium_base.so.0"
        local cmd = { cxxBin, "-shared", "-fuse-ld=lld", "-Wl,-soname," .. soName, "-Wl,-rpath,$ORIGIN", "-o", util.join(libDir, soName) }
        for _, o in ipairs(objs) do cmd[#cmd + 1] = o end
        cmd[#cmd + 1] = "-lpthread"
        ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        fs.symlink(soName, util.join(libDir, "libmini_chromium_base.so"))
    else
        local cmd = { arBin, "rcs", util.join(libDir, "libmini_chromium_base.a") }
        for _, o in ipairs(objs) do cmd[#cmd + 1] = o end
        ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
    end

    for _, d in ipairs({ "base", "build" }) do
        local srcD = util.join(ctx.src, d)
        if fs.isdir(srcD) then
            local dstD = util.join(incDir, d)
            fs.mkdirs(dstD)
            ctx.exec({ "sh", "-c",
                "cd '" .. srcD .. "' && find . -name '*.h' -exec cp --parents -a {} '" .. dstD .. "/' \\;" },
                { log = ctx.log })
        end
    end

    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "mini_chromium",
        description = ctx.description or "Chromium standalone mini_chromium base library",
        version = "0.1.0",
        libs = { "mini_chromium_base" },
        libs_private = { "-lpthread" },
        cflags = "-I${includedir}",
    })
    write_cmake_config(ctx, isShared)

    return {
        includes = { incDir },
        libdirs = { libDir },
        libs = { "mini_chromium_base" },
        link_flags = { "-lpthread" },
        binaries = {},
    }
end

local portDef = recipe.cmake {
    pre_build = function(ctx)
        local relSrcs = collect_posix_sources(ctx.src)
        assert(#relSrcs > 0, "gcpkg: chromium/mini-chromium: no source files discovered under base/")
        local srcLines = {}
        for _, r in ipairs(relSrcs) do srcLines[#srcLines + 1] = '  "' .. r .. '"' end

        fs.write(util.join(ctx.src, "CMakeLists.txt"), string.format([=[
cmake_minimum_required(VERSION 3.16)
project(MiniChromium LANGUAGES C CXX VERSION 0.1.0)

include(GNUInstallDirs)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "$ORIGIN")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "@loader_path")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

option(BUILD_SHARED_LIBS "Build shared library" OFF)

add_library(mini_chromium_base
%s
)
add_library(MiniChromium::base ALIAS mini_chromium_base)
set_target_properties(mini_chromium_base PROPERTIES
  VERSION ${PROJECT_VERSION}
  SOVERSION 0
)
target_include_directories(mini_chromium_base PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
)
target_link_libraries(mini_chromium_base PUBLIC pthread)
target_compile_features(mini_chromium_base PUBLIC cxx_std_20)

install(TARGETS mini_chromium_base
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)
install(DIRECTORY base build DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}" FILES_MATCHING PATTERN "*.h")
]=], table.concat(srcLines, "\n")))
    end,
    post_install = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local isShared = on["shared"] == true
        atomic.write_pkgconfig({
            prefix = ctx.prefix,
            name = "mini_chromium",
            description = ctx.description or "Chromium standalone mini_chromium base library",
            version = "0.1.0",
            libs = { "mini_chromium_base" },
            libs_private = { "-lpthread" },
            cflags = "-I${includedir}",
        })
        write_cmake_config(ctx, isShared)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "mini_chromium_base" },
        link_flags = { "-lpthread" },
        binaries = {},
    },
}

local cmakeBuild = portDef.build
portDef.build = function(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    if on["cc"] then return build_via_cc(ctx) end
    return cmakeBuild(ctx)
end

return portDef
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
