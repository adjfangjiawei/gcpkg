-- Pure build procedure for utf8-range--protocolbuffers.
-- All static metadata (port, version, version_range, license, homepage,
-- description, abi_surface, stdlib_support, source, dependencies) lives in features.yaml.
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
    apt = "libutf8-range-dev",
    dnf = "utf8-range-devel",
    brew = "utf8_range",
    pacman = "utf8-range",
    vcpkg = "utf8-range",
}

local function check_ctx_version_range(ctx)
    local lo, hi = tostring(ctx.version_range or ""):match("^([^%.]+%.[^%.]+)%.%.(.+)$")
    if lo and hi then
        atomic.check_version_range(ctx.name, ctx.version, lo, hi)
    end
end

local function cmake_escape(p)
    return tostring(p):gsub("\\", "/")
end

local function find_abseil_strings(ctx)
    local dep = atomic.find_dep(ctx, "abseil/strings")
    if dep and dep.prefix then return dep end
    for _, d in ipairs(ctx.all_dependencies or {}) do
        if d.name == "abseil/strings" and d.prefix then return d end
    end
    return nil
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
            libs = m.libs or { "utf8_validity", "utf8_range" },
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
        system_effects = res.system_effects or { tostring(chName) .. ":" .. tostring(res.package or "utf8_range") },
        includes = res.includes or (pfx and { util.join(pfx, "include") } or {}),
        libdirs = res.libdirs or (pfx and { util.join(pfx, "lib") } or {}),
        libs = { "utf8_validity", "utf8_range" },
        binaries = {},
    }
end

-- Zero-CMake direct Clang+LLD build mode (`[cc]` feature).
local function build_via_cc(ctx)
    local ver = ctx.version
    check_ctx_version_range(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    local isShared = on["shared"] == true

    local srcRoot = util.join(ctx.src, "third_party", "utf8_range")
    local abslDep = assert(find_abseil_strings(ctx), "gcpkg: utf8-range[cc]: missing abseil/strings")
    local depFlags = atomic.collect_dep_flags(ctx)

    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    local cmakeDir = util.join(libDir, "cmake", "utf8_range")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)
    fs.mkdirs(cmakeDir)

    for _, hdr in ipairs({ "utf8_range.h", "utf8_validity.h" }) do
        fs.write(util.join(incDir, hdr), assert(fs.read(util.join(srcRoot, hdr))))
    end

    local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
    local cxxBin = (ctx.compiler and ctx.compiler.cxx) or (ctx.env and ctx.env.CXX) or "clang++"
    local arBin = (ctx.compiler and ctx.compiler.ar) or (ctx.env and ctx.env.AR) or "ar"

    local incDirs = { srcRoot }
    for _, i in ipairs(depFlags.includes) do incDirs[#incDirs + 1] = i end

    local cObj = cc.compile {
        sources = { util.join(srcRoot, "utf8_range.c") },
        includes = incDirs,
        flags = { "-O2", "-fPIC", "-std=c11" },
        cxx = false,
        outdir = util.join(ctx.build_dir, "cc_range"),
        cwd = srcRoot,
        compiler = ccBin,
        exec = ctx.exec,
        record = ctx.record,
        log = ctx.log,
        tag = "utf8-range:c",
    }
    local cxxObj = cc.compile {
        sources = { util.join(srcRoot, "utf8_validity.cc") },
        includes = incDirs,
        flags = { "-O2", "-fPIC", "-std=c++17" },
        cxx = true,
        outdir = util.join(ctx.build_dir, "cc_validity"),
        cwd = srcRoot,
        compiler = cxxBin,
        exec = ctx.exec,
        record = ctx.record,
        log = ctx.log,
        tag = "utf8-range:cxx",
    }

    local soVer = ver:match("^%d+%.%d+%.%d+$") and ver or (ver .. ".0")
    local rangeOut, valOut
    if isShared then
        rangeOut = "libutf8_range.so." .. soVer
        valOut = "libutf8_validity.so." .. soVer
        local rpathArgs = { "-Wl,-rpath,$ORIGIN" }
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.prefix and fs.isdir(util.join(d.prefix, "lib")) then
                rpathArgs[#rpathArgs + 1] = "-Wl,-rpath,$ORIGIN/../../" .. util.basename(d.prefix) .. "/lib"
            end
        end
        local cmdR = { ccBin, "-shared", "-fuse-ld=lld", "-Wl,-soname," .. rangeOut, "-o", util.join(libDir, rangeOut), "-Wl,-rpath,$ORIGIN", cObj[1] }
        ctx.exec(cmdR, { cwd = srcRoot, log = ctx.log })
        fs.symlink(rangeOut, util.join(libDir, "libutf8_range.so"))

        local cmdV = { cxxBin, "-shared", "-fuse-ld=lld", "-Wl,-soname," .. valOut, "-o", util.join(libDir, valOut) }
        for _, rp in ipairs(rpathArgs) do cmdV[#cmdV + 1] = rp end
        cmdV[#cmdV + 1] = cxxObj[1]
        cmdV[#cmdV + 1] = cObj[1]
        for _, ld in ipairs(depFlags.libdirs) do cmdV[#cmdV + 1] = "-L" .. ld end
        for _, l in ipairs(depFlags.libs) do cmdV[#cmdV + 1] = "-l" .. l end
        for _, lf in ipairs(depFlags.link_flags) do cmdV[#cmdV + 1] = lf end
        ctx.exec(cmdV, { cwd = srcRoot, log = ctx.log })
        fs.symlink(valOut, util.join(libDir, "libutf8_validity.so"))
    else
        rangeOut = "libutf8_range.a"
        valOut = "libutf8_validity.a"
        ctx.exec({ arBin, "rcs", util.join(libDir, rangeOut), cObj[1] }, { cwd = srcRoot, log = ctx.log })
        ctx.exec({ arBin, "rcs", util.join(libDir, valOut), cxxObj[1], cObj[1] }, { cwd = srcRoot, log = ctx.log })
    end

    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "utf8_range",
        description = (ctx.description or "utf8_range") .. " (gcpkg cc build)",
        version = soVer,
        requires = { "absl_strings" },
        libs = { "utf8_validity", "utf8_range" },
        cflags = "-I${includedir}",
    })

    local kind = isShared and "SHARED" or "STATIC"
    local abslKey = util.basename(abslDep.prefix)
    local abslCfg = cmake_escape(util.join(abslDep.prefix, "lib", "cmake", "absl_strings"))

    fs.write(util.join(cmakeDir, "utf8_range-targets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET utf8_range::utf8_range)
  add_library(utf8_range::utf8_range %s IMPORTED)
  set_target_properties(utf8_range::utf8_range PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
  )
endif()
if(NOT TARGET utf8_range::utf8_validity)
  add_library(utf8_range::utf8_validity %s IMPORTED)
  set_target_properties(utf8_range::utf8_validity PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
    INTERFACE_LINK_LIBRARIES "absl::strings"
    INTERFACE_COMPILE_FEATURES "cxx_std_17"
  )
endif()
]], kind, rangeOut, kind, valOut))

    fs.write(util.join(cmakeDir, "utf8_range-config.cmake"), string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_UTF8_RANGE_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_UTF8_RANGE_LOADED TRUE)
  include(CMakeFindDependencyMacro)
  if(NOT TARGET absl::strings)
    find_package(absl_strings CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/absl_strings" "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)
  endif()
  include("${CMAKE_CURRENT_LIST_DIR}/utf8_range-targets.cmake")
endif()
]], abslKey, abslCfg))

    fs.write(util.join(cmakeDir, "utf8_range-config-version.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], soVer))

    return {
        includes = { incDir },
        libdirs = { libDir },
        libs = { "utf8_validity", "utf8_range" },
        binaries = {},
    }
end

local portDef = recipe.cmake {
    pre_build = function(ctx)
        local ver = ctx.version
        check_ctx_version_range(ctx)
        local soVer = ver:match("^%d+%.%d+%.%d+$") and ver or (ver .. ".0")
        local abslDep = assert(find_abseil_strings(ctx), "gcpkg: utf8-range: missing abseil/strings")
        local abslKey = util.basename(abslDep.prefix)
        local abslCfg = cmake_escape(util.join(abslDep.prefix, "lib", "cmake", "absl_strings"))

        local rpathEntries = { "$ORIGIN" }
        local appleRpathEntries = { "@loader_path" }
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.prefix and fs.isdir(util.join(d.prefix, "lib")) then
                local dk = util.basename(d.prefix)
                rpathEntries[#rpathEntries + 1] = "$ORIGIN/../../" .. dk .. "/lib"
                appleRpathEntries[#appleRpathEntries + 1] = "@loader_path/../../" .. dk .. "/lib"
            end
        end

        local cm = string.format([=[
cmake_minimum_required(VERSION 3.16)
project(utf8_range LANGUAGES C CXX VERSION %s)

include(CMakePackageConfigHelpers)
include(GNUInstallDirs)

set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

set(CMAKE_INSTALL_RPATH "%s")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "%s")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

find_package(absl_strings CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)

add_library(utf8_range third_party/utf8_range/utf8_range.c)
add_library(utf8_range::utf8_range ALIAS utf8_range)
set_target_properties(utf8_range PROPERTIES VERSION ${PROJECT_VERSION})
target_include_directories(utf8_range PUBLIC
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/third_party/utf8_range>
  $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)

add_library(utf8_validity third_party/utf8_range/utf8_validity.cc third_party/utf8_range/utf8_range.c)
add_library(utf8_range::utf8_validity ALIAS utf8_validity)
set_target_properties(utf8_validity PROPERTIES VERSION ${PROJECT_VERSION})
target_include_directories(utf8_validity PUBLIC
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/third_party/utf8_range>
  $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)
target_link_libraries(utf8_validity PUBLIC absl::strings)
target_compile_features(utf8_validity PUBLIC cxx_std_17)

install(TARGETS utf8_validity utf8_range
  EXPORT utf8_range-targets
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)
install(FILES
  third_party/utf8_range/utf8_range.h
  third_party/utf8_range/utf8_validity.h
  DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}"
)
install(EXPORT utf8_range-targets
  NAMESPACE utf8_range::
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/utf8_range"
)

file(WRITE "${CMAKE_BINARY_DIR}/utf8_range-config.cmake" [==[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_UTF8_RANGE_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_UTF8_RANGE_LOADED TRUE)
  include(CMakeFindDependencyMacro)
  if(NOT TARGET absl::strings)
    find_package(absl_strings CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/absl_strings" "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)
  endif()
  include("${CMAKE_CURRENT_LIST_DIR}/utf8_range-targets.cmake")
endif()
]==])
install(FILES "${CMAKE_BINARY_DIR}/utf8_range-config.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/utf8_range"
)

write_basic_package_version_file(
  "${CMAKE_BINARY_DIR}/utf8_range-config-version.cmake"
  VERSION ${PROJECT_VERSION}
  COMPATIBILITY AnyNewerVersion
)
install(FILES "${CMAKE_BINARY_DIR}/utf8_range-config-version.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/utf8_range"
)

file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/utf8_range.pc" CONTENT
"prefix=${CMAKE_INSTALL_PREFIX}\nexec_prefix=\${prefix}\nlibdir=${CMAKE_INSTALL_FULL_LIBDIR}\nincludedir=${CMAKE_INSTALL_FULL_INCLUDEDIR}\n\nName: utf8_range\nDescription: Google UTF-8 range SIMD validation library\nVersion: ${PROJECT_VERSION}\nRequires: absl_strings\nLibs: -L\${libdir} -lutf8_validity -lutf8_range\nCflags: -I\${includedir}\n")
install(FILES "${CMAKE_BINARY_DIR}/utf8_range.pc"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/pkgconfig"
)
]=],
            soVer,
            table.concat(rpathEntries, ";"),
            table.concat(appleRpathEntries, ";"),
            abslCfg,
            abslKey, abslCfg
        )
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "utf8_validity", "utf8_range" },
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
