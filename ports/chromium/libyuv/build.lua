-- Pure build procedure for chromium/libyuv (atomic library only; CLI lives in chromium/libyuv/cli).
-- All static metadata lives in features.yaml. Zero post_install rm hacks.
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
        local fs = ctx.fs
        local atomic = ctx.use("plugins/recipe").atomic
        local cc = (ctx.has and ctx.has("plugins/systems/cc")) and ctx.use("plugins/systems/cc") or nil
        local channels = {
            selected_os_feature = function() return (ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin") and ctx.mode or nil end,
            resolve = function(_, n) return ctx.use("plugins/channels/" .. tostring(n)) end,
            install_pkg = function(c, s) return ctx.use("plugins/recipe").install_channel(c, s) end,
        }
        local _spec = (function()
local CHANNEL_PACKAGES = {
    apt = "libyuv-dev",
    dnf = "libyuv-devel",
    brew = "libyuv",
    pacman = "libyuv",
    vcpkg = "libyuv",
}

local function detect_yuv_version(srcRoot, fallback)
    local hdr = fs.read(util.join(srcRoot, "include", "libyuv", "version.h")) or ""
    local v = hdr:match("#define%s+LIBYUV_VERSION%s+(%d+)")
    return v or tostring(fallback or "1899")
end

local function install_via_channel(ctx, chName)
    if chName == "vcpkg" then
        local m = channels.resolve("vcpkg", CHANNEL_PACKAGES.vcpkg, {
            store = ctx.store, ports = ctx.ports, log = ctx.log, env = ctx.env,
        })
        return {
            scope = "system",
            system_effects = { "vcpkg:" .. CHANNEL_PACKAGES.vcpkg },
            includes = m.includes or {},
            libdirs = m.libdirs or {},
            libs = m.libs or { "yuv" },
            binaries = {},
        }
    end
    local res = channels.install_pkg(chName, CHANNEL_PACKAGES, {
        store = ctx.store, roots = ctx.ports, ctx = ctx,
        exec = ctx.exec, log = ctx.log, env = ctx.env,
    })
    local pfx = res.prefix
    return {
        scope = "system",
        system_effects = res.system_effects or { tostring(chName) .. ":" .. tostring(res.package or "libyuv") },
        includes = res.includes or (pfx and { util.join(pfx, "include") } or {}),
        libdirs = res.libdirs or (pfx and { util.join(pfx, "lib") } or {}),
        libs = { "yuv" },
        binaries = {},
    }
end

local function write_cmake_config(ctx, isShared, verStr)
    local libDir = util.join(ctx.prefix, "lib")
    local cmakeDir = util.join(libDir, "cmake", "libyuv")
    fs.mkdirs(cmakeDir)
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and "libyuv.so" or "libyuv.a"

    fs.write(util.join(cmakeDir, "libyuvTargets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET libyuv::yuv)
  add_library(libyuv::yuv %s IMPORTED)
  set_target_properties(libyuv::yuv PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
  )
endif()
]], kind, libFile))

    fs.write(util.join(cmakeDir, "libyuvConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_LIBYUV_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_LIBYUV_LOADED TRUE)
  include("${CMAKE_CURRENT_LIST_DIR}/libyuvTargets.cmake")
endif()
]])

    fs.write(util.join(cmakeDir, "libyuvConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "0.0.%s")
set(PACKAGE_VERSION_COMPATIBLE TRUE)
set(PACKAGE_VERSION_EXACT FALSE)
]], verStr))
end

-- Zero-CMake direct Clang+LLD build mode (`[cc]` feature).
local function build_via_cc(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    local isShared = on["shared"] == true
    local withJpeg = on["jpeg"] == true or ctx.option("with_jpeg", false)
    local verStr = detect_yuv_version(ctx.src, ctx.version)

    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)

    local srcs = atomic.collect_files(util.join(ctx.src, "source"), { "%.cc$" }, {})
    assert(#srcs > 0, "gcpkg: chromium/libyuv[cc]: no source/*.cc files found")

    local cxxBin = (ctx.compiler and ctx.compiler.cxx) or (ctx.env and ctx.env.CXX) or "clang++"
    local arBin = (ctx.compiler and ctx.compiler.ar) or (ctx.env and ctx.env.AR) or "ar"
    local incDirs = { util.join(ctx.src, "include") }
    local flags = { "-O2", "-fPIC", "-std=c++17" }
    local depFlags = atomic.collect_dep_flags(ctx)
    if withJpeg then
        flags[#flags + 1] = "-DHAVE_JPEG"
        for _, i in ipairs(depFlags.includes) do incDirs[#incDirs + 1] = i end
    end

    local objs = cc.compile {
        sources = srcs,
        includes = incDirs,
        flags = flags,
        cxx = true,
        outdir = util.join(ctx.build_dir, "cc_objs"),
        cwd = ctx.src,
        compiler = cxxBin,
        jobs = ctx.jobs,
        exec = ctx.exec,
        record = ctx.record,
        log = ctx.log,
        tag = "libyuv:cxx",
    }

    if isShared then
        local soName = "libyuv.so.0"
        local cmd = { cxxBin, "-shared", "-fuse-ld=lld", "-Wl,-soname," .. soName, "-Wl,-rpath,$ORIGIN", "-o", util.join(libDir, soName) }
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.prefix and fs.isdir(util.join(d.prefix, "lib")) then
                cmd[#cmd + 1] = "-Wl,-rpath,$ORIGIN/../../" .. util.basename(d.prefix) .. "/lib"
            end
        end
        for _, o in ipairs(objs) do cmd[#cmd + 1] = o end
        if withJpeg then
            for _, ld in ipairs(depFlags.libdirs) do cmd[#cmd + 1] = "-L" .. ld end
            for _, l in ipairs(depFlags.libs) do cmd[#cmd + 1] = "-l" .. l end
        end
        cmd[#cmd + 1] = "-lm"
        ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        fs.symlink(soName, util.join(libDir, "libyuv.so"))
    else
        local cmd = { arBin, "rcs", util.join(libDir, "libyuv.a") }
        for _, o in ipairs(objs) do cmd[#cmd + 1] = o end
        ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
    end

    ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", incDir .. "/" }, { log = ctx.log })

    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "libyuv",
        description = ctx.description or "YUV conversion, scaling, and rotation SIMD library",
        version = "0.0." .. verStr,
        libs = { "yuv" },
        libs_private = { "-lm" },
        cflags = "-I${includedir}",
    })
    write_cmake_config(ctx, isShared, verStr)

    return {
        includes = { incDir },
        libdirs = { libDir },
        libs = { "yuv" },
        binaries = {},
    }
end

local portDef = recipe.cmake {
    pre_build = function(ctx)
        local verStr = detect_yuv_version(ctx.src, ctx.version)
        local on = ctx.features and ctx.features.enabled or {}
        local withJpeg = on["jpeg"] == true or ctx.option("with_jpeg", false)

        local rpathEntries = { "$ORIGIN" }
        local appleRpathEntries = { "@loader_path" }
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.prefix and fs.isdir(util.join(d.prefix, "lib")) then
                local dk = util.basename(d.prefix)
                rpathEntries[#rpathEntries + 1] = "$ORIGIN/../../" .. dk .. "/lib"
                appleRpathEntries[#appleRpathEntries + 1] = "@loader_path/../../" .. dk .. "/lib"
            end
        end

        local jpegBlock = ""
        if withJpeg then
            local depFlags = atomic.collect_dep_flags(ctx)
            local incs = {}
            for _, i in ipairs(depFlags.includes) do incs[#incs + 1] = '"' .. i:gsub("\\", "/") .. '"' end
            local ldirs = {}
            for _, l in ipairs(depFlags.libdirs) do ldirs[#ldirs + 1] = '"' .. l:gsub("\\", "/") .. '"' end
            local libs = {}
            for _, l in ipairs(depFlags.libs) do libs[#libs + 1] = l end
            jpegBlock = string.format([[
target_compile_definitions(yuv PRIVATE HAVE_JPEG)
target_include_directories(yuv PRIVATE %s)
target_link_directories(yuv PUBLIC %s)
target_link_libraries(yuv PUBLIC %s)
]], table.concat(incs, " "), table.concat(ldirs, " "), table.concat(libs, " "))
        end

        -- Atomic library-only CMakeLists.txt (zero yuvconvert/test redundancy, zero post_install rm hacks).
        fs.write(util.join(ctx.src, "CMakeLists.txt"), string.format([=[
cmake_minimum_required(VERSION 3.16)
project(libyuv LANGUAGES C CXX VERSION 0.0.%s)

include(GNUInstallDirs)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "%s")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "%s")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

option(BUILD_SHARED_LIBS "Build shared library" OFF)
option(LIBYUV_WITH_JPEG "Enable MJPEG decoding via libjpeg-turbo" OFF)

file(GLOB LIBYUV_SRCS CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/source/*.cc")
add_library(yuv ${LIBYUV_SRCS})
add_library(libyuv::yuv ALIAS yuv)
set_target_properties(yuv PROPERTIES
  VERSION ${PROJECT_VERSION}
  SOVERSION 0
)
target_include_directories(yuv PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"
  "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
)
%s
install(TARGETS yuv
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)
install(DIRECTORY include/ DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")
]=], verStr, table.concat(rpathEntries, ";"), table.concat(appleRpathEntries, ";"), jpegBlock))
    end,
    post_install = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local isShared = on["shared"] == true
        local verStr = detect_yuv_version(ctx.src, ctx.version)
        atomic.write_pkgconfig({
            prefix = ctx.prefix,
            name = "libyuv",
            description = ctx.description or "YUV conversion, scaling, and rotation SIMD library",
            version = "0.0." .. verStr,
            libs = { "yuv" },
            libs_private = { "-lm" },
            cflags = "-I${includedir}",
        })
        write_cmake_config(ctx, isShared, verStr)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "yuv" },
        binaries = {},
    },
}

local cmakeBuild = portDef.build
portDef.build = function(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    local osCh = channels.selected_os_feature(on, ctx.ports)
    if osCh then return install_via_channel(ctx, osCh) end
    if on["vcpkg"] then return install_via_channel(ctx, "vcpkg") end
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
