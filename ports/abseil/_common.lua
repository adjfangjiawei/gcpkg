-- ports/abseil/_common.lua -- Shared version-resilient atomic build engine for Abseil.
--
-- Supported upstream version range: Abseil LTS 20230802.0 .. 20269999.0
-- Architecture (per docs/REQUIREMENTS_AND_PRINCIPLES.md):
--   * Zero redundant full-repo builds, zero post_install deletion hacks.
--   * Every atomic subport compiles ONLY its own `absl/<subdir>/CMakeLists.txt`
--     targets using upstream's own `AbseilHelpers.cmake` and `AbseilConfigureCopts.cmake`,
--     preserving 100% of official VERSION/SOVERSION, INSTALL_RPATH "$ORIGIN",
--     ABSL_DEFAULT_COPTS, HWAES runtime-dispatched copts, ABSL_PROPAGATE_CXX_STD,
--     options.h ABI pinning, pkg-config .pc files, and absl::* CMake targets.
--   * Zero hardcoded source file lists or library whitelists: targets and link
--     order are discovered dynamically from upstream CMakeLists.txt at build time.
--   * Dual-stdlib ready (`libstdc++` and `libc++`) with Clang + LLD first-class.

local fs = nil -- bound lazily from ctx.fs inside build/hooks
local util = require("gcpkg.util")

local M = {}

local function _lazy_recipe(ctx) return ctx.use("plugins/recipe") end
local function _lazy_atomic(ctx) return ctx.use("plugins/recipe").atomic end
local function _lazy_tc(ctx) return ctx.use("plugins/toolchain/c-toolchain") end
local function _lazy_cc(ctx) return ctx.use("plugins/systems/cc") end
local function _lazy_profile(ctx)
    if ctx and ctx.has and ctx.has("plugins/toolchain/c-toolchain") then
        return ctx.use("plugins/toolchain/c-toolchain").target_profile(ctx.target_facts)
    end
    return (ctx and ctx.target_facts) or {}
end
local function _handle_channel_mode(ctx)
    if ctx and ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
        local ch = ctx.use(ctx.mode_def.channel.provider)
        local fn = ch.install or ch.install_pkg
        return fn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
    end
    return nil
end

M.CHANNEL_PACKAGES = {
    apt      = "libabsl-dev",
    dnf      = "abseil-cpp-devel",
    pacman   = "abseil-cpp",
    apk      = "abseil-cpp-dev",
    zypper   = "abseil-cpp-devel",
    nix      = "nixpkgs.abseil-cpp",
    brew     = "abseil",
    macports = "abseil",
    vcpkg    = "abseil",
    default  = "abseil",
}

local function tri_flag(v)
    local s = tostring(v)
    return (s ~= "" and s ~= "0") and "TRUE" or "FALSE"
end

local function cmake_escape(p)
    return tostring(p or ""):gsub("\\", "/")
end

local function check_ver_range(ctx, ver)
    local lo, hi = tostring(ctx.version_range or ""):match("^(.-)%.%.(.+)$")
    if lo and hi and lo ~= "" and hi ~= "" then
        _lazy_atomic(ctx).check_version_range(ctx.name, ver, lo, hi)
    end
end

-- Idempotently preserve upstream's root CMakeLists.txt before generating a lean
-- atomic entrypoint, and dynamically extract VERSION + ABSL_SOVERSION.
local function read_upstream_meta(ctx)
    local portName = ctx.name
    local rootCm = util.join(ctx.src, "CMakeLists.txt")
    local origCm = util.join(ctx.src, "CMakeLists.upstream.txt")
    if not fs.isfile(origCm) and fs.isfile(rootCm) then
        fs.write(origCm, fs.read(rootCm) or "")
    end
    local txt = fs.read(origCm) or fs.read(rootCm) or ""
    local ver = assert(ctx.version, portName .. ": missing version in features.yaml")
    local projVer = txt:match("project%s*%([^%)]-VERSION%s+([%d%.]+)")
        or tostring(ver):match("^(%d+)")
        or "20240722"
    local sover = txt:match('set%s*%(%s*ABSL_SOVERSION%s+"([^"]+)"%s*%)')
        or txt:match("set%s*%(%s*ABSL_SOVERSION%s+([^%s%)]+)%s*%)")
        or (projVer:sub(3, 6) .. ".0.0")
    check_ver_range(ctx, ver)
    return projVer, sover
end

-- Dynamically discover all non-TESTONLY absl_cc_library target names declared
-- in upstream `absl/<subdir>/CMakeLists.txt` (filtered for strings vs cord).
local function scan_local_targets(cmPath, filterMode)
    local txt = fs.read(cmPath) or ""
    local targets = {}
    local seen = {}
    for block in txt:gmatch("absl_cc_library%s*(%b())") do
        if not block:match("%f[%w_]TESTONLY%f[^%w_]") then
            local name = block:match("%f[%w_]NAME%s+\"?([%w_]+)\"?")
            if name and not seen[name] then
                local isCord = (name == "cord" or name:sub(1, 5) == "cord_" or name:sub(1, 5) == "cordz")
                local keep = true
                if filterMode == "exclude_cord" and isCord then keep = false end
                if filterMode == "only_cord" and not isCord then keep = false end
                if keep then
                    seen[name] = true
                    targets[#targets + 1] = name
                end
            end
        end
    end
    return targets
end

-- Collect direct installed `abseil/*` dependency modules from ctx.dependencies.
-- Using direct dependencies avoids redundant O(N^2) find_package calls during
-- configure because each installed absl_<dep>Config.cmake transitively pulls
-- its own direct dependencies guarded by `if(NOT absl_<dep>_FOUND)`.
local function collect_absl_deps(ctx, list)
    local deps = {}
    local seen = {}
    for _, dep in ipairs(list or ctx.dependencies or {}) do
        if type(dep) == "table" and type(dep.name) == "string" and dep.name:sub(1, 7) == "abseil/" then
            local mod = dep.name:sub(8)
            if mod ~= "" and not seen[mod] and dep.prefix and fs.isdir(dep.prefix) then
                local pkgName = "absl_" .. mod
                local cfgDir = util.join(dep.prefix, "lib", "cmake", pkgName)
                if fs.isdir(cfgDir) then
                    seen[mod] = true
                    deps[#deps + 1] = {
                        mod = mod,
                        key = dep.key or util.basename(dep.prefix),
                        pkg = pkgName,
                        prefix = dep.prefix,
                        cfg_dir = cfgDir,
                    }
                end
            end
        end
    end
    return deps
end

-- Compute reverse-topological static link order (dependents before dependencies)
-- from the configure-time `.gcpkg-absl-libs.txt` ledger (zero hardcoded lib lists).
local function read_sorted_libs(prefix, mod)
    local ledger = util.join(prefix, "lib", "cmake", "absl_" .. mod, "gcpkg-libs.txt")
    local txt = fs.read(ledger)
    if not txt or txt == "" then
        return {}
    end
    local nodes = {}
    local nodeSet = {}
    local depMap = {}
    for line in txt:gmatch("[^\r\n]+") do
        local name, rest = line:match("^([%w_]+)%s*(.*)$")
        if name then
            if not nodeSet[name] then
                nodeSet[name] = true
                nodes[#nodes + 1] = name
                depMap[name] = {}
            end
            for d in rest:gmatch("([%w_]+)") do
                depMap[name][#depMap[name] + 1] = d
            end
        end
    end
    -- Post-order DFS emits dependencies before dependents; reversing gives
    -- dependents before dependencies, which is exact static archive link order.
    local visited = {}
    local post = {}
    local function dfs(u)
        if visited[u] then return end
        visited[u] = true
        for _, v in ipairs(depMap[u] or {}) do
            if nodeSet[v] then dfs(v) end
        end
        post[#post + 1] = u
    end
    for _, n in ipairs(nodes) do dfs(n) end
    local ordered = {}
    for i = #post, 1, -1 do
        ordered[#ordered + 1] = "absl_" .. post[i]
    end
    return ordered
end

-- L0 foundation port: `abseil/headers`.
-- Installs the single canonical `include/absl/` tree with upstream-exact
-- `absl/base/options.h` C++17/20 ABI pinning, `absl_headers.pc`, and
-- `absl_headersConfig.cmake` exporting `absl::headers`. Zero C++ compilation.
-- All static metadata lives exclusively in `ports/abseil/headers/features.yaml`.
function M.headers_port()
    return recipe.cmake {
        pre_build = function(ctx)
        fs = ctx.fs
            local projVer = read_upstream_meta(ctx)
            local cm = string.format([=[
cmake_minimum_required(VERSION 3.16)
project(absl_headers LANGUAGES CXX VERSION %s)

list(APPEND CMAKE_MODULE_PATH
  "${CMAKE_CURRENT_LIST_DIR}/CMake"
  "${CMAKE_CURRENT_LIST_DIR}/absl/copts"
)

include(CMakePackageConfigHelpers)
include(GNUInstallDirs)
find_package(Threads REQUIRED)

option(ABSL_PROPAGATE_CXX_STD "Propagate C++ standard to targets" ON)
option(ABSL_USE_SYSTEM_INCLUDES "Mark Abseil headers as SYSTEM includes" OFF)

# Detect C++ standard feature using upstream's exact mechanism when available.
if(NOT DEFINED ABSL_INTERNAL_CXX_STD_FEATURE)
  if(ABSL_INTERNAL_AT_LEAST_CXX20)
    set(ABSL_INTERNAL_CXX_STD_FEATURE cxx_std_20)
  elseif(ABSL_INTERNAL_AT_LEAST_CXX17)
    set(ABSL_INTERNAL_CXX_STD_FEATURE cxx_std_17)
  else()
    set(ABSL_INTERNAL_CXX_STD_FEATURE cxx_std_14)
  endif()
endif()

add_library(headers INTERFACE)
add_library(absl::headers ALIAS headers)
if(ABSL_USE_SYSTEM_INCLUDES)
  target_include_directories(headers SYSTEM INTERFACE
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  )
else()
  target_include_directories(headers INTERFACE
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  )
endif()
target_link_libraries(headers INTERFACE Threads::Threads)
if(ABSL_PROPAGATE_CXX_STD)
  target_compile_features(headers INTERFACE ${ABSL_INTERNAL_CXX_STD_FEATURE})
endif()

install(TARGETS headers EXPORT absl_headersTargets)
install(EXPORT absl_headersTargets
  NAMESPACE absl::
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/absl_headers"
)

file(WRITE "${CMAKE_BINARY_DIR}/absl_headersConfig.cmake" [==[
get_property(_gcpkg_absl_headers_loaded GLOBAL PROPERTY _GCPKG_ABSL_headers_LOADED)
if(NOT _gcpkg_absl_headers_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_ABSL_headers_LOADED TRUE)
  include(CMakeFindDependencyMacro)
  if(NOT TARGET Threads::Threads)
    find_dependency(Threads)
  endif()
  include("${CMAKE_CURRENT_LIST_DIR}/absl_headersTargets.cmake")
endif()
]==])
install(FILES "${CMAKE_BINARY_DIR}/absl_headersConfig.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/absl_headers"
)

write_basic_package_version_file(
  "${CMAKE_BINARY_DIR}/absl_headersConfigVersion.cmake"
  VERSION ${PROJECT_VERSION}
  COMPATIBILITY AnyNewerVersion
)
install(FILES "${CMAKE_BINARY_DIR}/absl_headersConfigVersion.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/absl_headers"
)

# Install public headers once (excluding copts and testdata).
install(DIRECTORY absl
  DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}"
  FILES_MATCHING
    PATTERN "*.inc"
    PATTERN "*.h"
    PATTERN "copts" EXCLUDE
    PATTERN "testdata" EXCLUDE
)

# Upstream-exact options.h ABI pinning (from root CMakeLists.txt).
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/absl/base/options.h" ABSL_INTERNAL_OPTIONS_H_CONTENTS)
if(ABSL_INTERNAL_AT_LEAST_CXX20)
  foreach(FEATURE "ORDERING")
    string(REPLACE
      "#define ABSL_OPTION_USE_STD_${FEATURE} 2"
      "#define ABSL_OPTION_USE_STD_${FEATURE} 1"
      ABSL_INTERNAL_OPTIONS_H_PINNED
      "${ABSL_INTERNAL_OPTIONS_H_CONTENTS}")
    set(ABSL_INTERNAL_OPTIONS_H_CONTENTS "${ABSL_INTERNAL_OPTIONS_H_PINNED}")
  endforeach()
endif()
if(ABSL_INTERNAL_AT_LEAST_CXX17)
  foreach(FEATURE "ANY" "OPTIONAL" "STRING_VIEW" "VARIANT")
    string(REPLACE
      "#define ABSL_OPTION_USE_STD_${FEATURE} 2"
      "#define ABSL_OPTION_USE_STD_${FEATURE} 1"
      ABSL_INTERNAL_OPTIONS_H_PINNED
      "${ABSL_INTERNAL_OPTIONS_H_CONTENTS}")
    set(ABSL_INTERNAL_OPTIONS_H_CONTENTS "${ABSL_INTERNAL_OPTIONS_H_PINNED}")
  endforeach()
endif()
string(REGEX REPLACE
  "#define ABSL_OPTION_USE_STD_([^ ]*) 2"
  "#define ABSL_OPTION_USE_STD_\\1 0"
  ABSL_INTERNAL_OPTIONS_H_PINNED
  "${ABSL_INTERNAL_OPTIONS_H_CONTENTS}")
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/options-pinned.h" CONTENT "${ABSL_INTERNAL_OPTIONS_H_PINNED}")
install(FILES "${CMAKE_BINARY_DIR}/options-pinned.h"
  DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/absl/base"
  RENAME "options.h"
)

# Standard pkg-config file so all module .pc files inherit the canonical include dir.
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/lib/pkgconfig/absl_headers.pc" CONTENT
"prefix=\${pcfiledir}/../..\nexec_prefix=\${prefix}\nincludedir=\${prefix}/include\n\nName: absl_headers\nDescription: Abseil canonical headers\nURL: https://abseil.io/\nVersion: ${PROJECT_VERSION}\nCflags: -I\${includedir}\n")
install(FILES "${CMAKE_BINARY_DIR}/lib/pkgconfig/absl_headers.pc"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/pkgconfig"
)
]=], projVer)
            fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
        end,
        cmake = {
            generator = "Ninja",
            defines = function()
                local f = _lazy_profile(ctx)
                return {
                    ABSL_INTERNAL_AT_LEAST_CXX17 = tri_flag(f.cxx17_capable),
                    ABSL_INTERNAL_AT_LEAST_CXX20 = tri_flag(f.cxx20_capable),
                }
            end,
        },
        exports = {
            includes = { "@PREFIX@/include" },
            libdirs = {},
            libs = {},
            link_flags = { "-lpthread" },
            binaries = {},
        },
    }
end

-- Parse full absl_cc_library definitions (NAME, SRCS, DEPS) from upstream
-- `absl/<subdir>/CMakeLists.txt` for zero-CMake direct `[cc]` builds.
local KW_SET = {
    NAME = true, HDRS = true, SRCS = true, COPTS = true, DEFINES = true,
    LINKOPTS = true, DEPS = true, PUBLIC = true, TESTONLY = true,
    DISABLE_INSTALL = true,
}

local function parse_absl_libraries(cmPath, subDirPath, filterMode)
    local txt = fs.read(cmPath) or ""
    local libs = {}
    local seen = {}
    for block in txt:gmatch("absl_cc_library%s*(%b())") do
        if not block:match("%f[%w_]TESTONLY%f[^%w_]") then
            local inner = block:sub(2, -2):gsub("#[^\r\n]*", "")
            local toks = {}
            for tok in inner:gmatch("%S+") do
                toks[#toks + 1] = tok:gsub('^"(.*)"$', "%1")
            end
            local name, section = nil, nil
            local srcs, deps = {}, {}
            for _, t in ipairs(toks) do
                if KW_SET[t] then
                    section = t
                elseif section == "NAME" and not name then
                    name = t
                elseif section == "SRCS" then
                    if t:match("%.cc$") or t:match("%.c$") then
                        local full = util.join(subDirPath, t)
                        if fs.isfile(full) then
                            srcs[#srcs + 1] = full
                        end
                    end
                elseif section == "DEPS" then
                    local depTarget = t:match("^absl::([%w_]+)$")
                    if depTarget then
                        deps[#deps + 1] = depTarget
                    end
                end
            end
            if name and not seen[name] then
                local isCord = (name == "cord" or name:sub(1, 5) == "cord_" or name:sub(1, 5) == "cordz")
                local keep = true
                if filterMode == "exclude_cord" and isCord then keep = false end
                if filterMode == "only_cord" and not isCord then keep = false end
                if keep then
                    seen[name] = true
                    libs[#libs + 1] = { name = name, srcs = srcs, deps = deps }
                end
            end
        end
    end
    return libs
end

-- Install an Abseil module via an OS channel port (apt/dnf/brew/pacman/system)
-- or foreign channel port (vcpkg), preserving scope="system" & reinstall policy.
local function install_via_channel(ctx, mod, chName)
    if chName == "vcpkg" then
        local m = channels.resolve("vcpkg", M.CHANNEL_PACKAGES.vcpkg, {
            store = ctx.store, ports = ctx.ports, log = ctx.log, env = ctx.env,
        })
        return {
            scope = "system",
            system_effects = { "vcpkg:" .. M.CHANNEL_PACKAGES.vcpkg },
            includes = m.includes or {},
            libdirs = m.libdirs or {},
            libs = m.libs or {},
            link_flags = m.link_flags or { "-lpthread" },
            binaries = {},
        }
    end
    local res = channels.install_pkg(chName, M.CHANNEL_PACKAGES, {
        store = ctx.store, roots = ctx.ports, ctx = ctx,
        exec = ctx.exec, log = ctx.log, env = ctx.env,
    })
    local pfx = res.prefix
    return {
        scope = "system",
        system_effects = res.system_effects or { tostring(chName) .. ":" .. tostring(res.package or "abseil") },
        includes = res.includes or (pfx and { util.join(pfx, "include") } or {}),
        libdirs = res.libdirs or (pfx and { util.join(pfx, "lib") } or {}),
        libs = {},
        link_flags = { "-lpthread" },
        binaries = {},
    }
end

-- Zero-CMake direct gcpkg build mode (`[cc]` feature): parses upstream
-- `absl/<subdir>/CMakeLists.txt` dynamically, compiles with Clang + LLD,
-- emits libabsl_*.a / libabsl_*.so.<sover> + Config.cmake + Targets.cmake + .pc.
local function build_via_cc(ctx, mod, subdir, filterMode)
    local portName = ctx.name
    local projVer, sover = read_upstream_meta(ctx)
    local subDirPath = util.join(ctx.src, "absl", subdir)
    local subCm = util.join(subDirPath, "CMakeLists.txt")
    assert(fs.isfile(subCm), "gcpkg: " .. portName .. "[cc]: missing upstream " .. subCm)

    local headersDep = atomic.find_dep(ctx, "abseil/headers")
    assert(headersDep and headersDep.prefix, "gcpkg: " .. portName .. "[cc]: missing abseil/headers")
    local headersInc = util.join(headersDep.prefix, "include")

    local directDeps = collect_absl_deps(ctx, ctx.dependencies)
    local allDeps = collect_absl_deps(ctx, ctx.all_dependencies)
    local libs = parse_absl_libraries(subCm, subDirPath, filterMode)

    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    local cmakeDir = util.join(libDir, "cmake", "absl_" .. mod)
    local pcDir = util.join(libDir, "pkgconfig")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)
    fs.mkdirs(cmakeDir)
    fs.mkdirs(pcDir)

    local isShared = (ctx.linkage and ctx.linkage() == "shared") or (ctx.features and ctx.features.enabled["shared"] == true)
    local localSet = {}
    for _, item in ipairs(libs) do localSet[item.name] = true end
    local knownExt = {}
    for _, d in ipairs(allDeps) do
        local tf = util.join(d.cfg_dir, d.pkg .. "Targets.cmake")
        local ttxt = fs.read(tf) or ""
        for tn in ttxt:gmatch("add_library%(absl::([%w_]+)") do
            knownExt[tn] = true
        end
    end

    local rpathArgs = { "-Wl,-rpath,$ORIGIN" }
    for _, d in ipairs(allDeps) do
        if d.mod ~= "headers" and d.key then
            rpathArgs[#rpathArgs + 1] = "-Wl,-rpath,$ORIGIN/../../" .. d.key .. "/lib"
        end
    end

    local ledgerLines = {}
    local targetBlocks = {}
    local compiledMap = {}
    for _, item in ipairs(libs) do
        local tgt = "absl::" .. item.name
        local libBase = "absl_" .. item.name
        local ifaceDeps = { "absl::headers" }
        local pcRequires = { "absl_headers" }
        local localDeps = {}
        for _, d in ipairs(item.deps) do
            if localSet[d] then
                localDeps[#localDeps + 1] = d
                ifaceDeps[#ifaceDeps + 1] = "absl::" .. d
                pcRequires[#pcRequires + 1] = "absl_" .. d
            elseif knownExt[d] then
                ifaceDeps[#ifaceDeps + 1] = "absl::" .. d
                pcRequires[#pcRequires + 1] = "absl_" .. d
            else
                ifaceDeps[#ifaceDeps + 1] = "absl::headers"
            end
        end
        if #item.srcs > 0 then
            compiledMap[item.name] = true
            ledgerLines[#ledgerLines + 1] = item.name .. (#localDeps > 0 and (" " .. table.concat(localDeps, " ")) or "")
            local outSub = util.join(ctx.build_dir, "cc_" .. item.name)
            fs.mkdirs(outSub)
            local cxxflags = { "-std=c++17", "-O2", "-fPIC", "-Wall", "-Wextra", "-Wno-sign-compare", "-Wno-unused-parameter" }
            if isShared then
                local objs = {}
                local cxxBin = ctx.env.CXX or "c++"
                for idx, srcFile in ipairs(item.srcs) do
                    local obj = util.join(outSub, string.format("%02d_%s.o", idx, util.basename(srcFile)))
                    local cmd = { cxxBin, "-c", srcFile, "-o", obj, "-I" .. headersInc, "-I" .. ctx.src }
                    for _, fl in ipairs(cxxflags) do cmd[#cmd + 1] = fl end
                    ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
                    objs[#objs + 1] = obj
                end
                local soVerFile = util.join(libDir, "lib" .. libBase .. ".so." .. sover)
                local soLink = util.join(libDir, "lib" .. libBase .. ".so")
                local lcmd = util.concat({ cxxBin, "-shared" }, _lazy_tc(ctx).linker_flags(), { "-Wl,-soname,lib" .. libBase .. ".so." .. sover, "-o", soVerFile })
                for _, rp in ipairs(rpathArgs) do lcmd[#lcmd + 1] = rp end
                for _, o in ipairs(objs) do lcmd[#lcmd + 1] = o end
                lcmd[#lcmd + 1] = "-L" .. libDir
                for _, ld in ipairs(ctx.libdirs or {}) do lcmd[#lcmd + 1] = "-L" .. ld end
                for _, d in ipairs(localDeps) do
                    if compiledMap[d] then lcmd[#lcmd + 1] = "-labsl_" .. d end
                end
                for _, l in ipairs(ctx.libs or {}) do lcmd[#lcmd + 1] = "-l" .. l end
                lcmd[#lcmd + 1] = "-lpthread"
                ctx.exec(lcmd, { cwd = ctx.src, log = ctx.log })
                fs.symlink("lib" .. libBase .. ".so." .. sover, soLink)
                targetBlocks[#targetBlocks + 1] = string.format([[
if(NOT TARGET %s)
  add_library(%s SHARED IMPORTED)
  set_target_properties(%s PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/lib%s.so.%s"
    IMPORTED_SONAME "lib%s.so.%s"
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
    INTERFACE_LINK_LIBRARIES "%s"
  )
endif()]], tgt, tgt, tgt, libBase, sover, libBase, sover, table.concat(util.uniq(ifaceDeps), ";"))
            else
                local objs = _lazy_cc(ctx).compile {
                    sources = item.srcs,
                    includes = { headersInc, ctx.src },
                    flags = cxxflags,
                    cxx = true,
                    outdir = outSub,
                    cwd = ctx.src,
                    compiler = ctx.compiler and ctx.compiler.cxx or nil,
                    exec = ctx.exec,
                    record = ctx.record,
                    log = ctx.log,
                    tag = portName .. ":" .. item.name,
                }
                local archivePath = util.join(libDir, "lib" .. libBase .. ".a")
                local arBin = (_lazy_tc(ctx).bintool("ar")) or "ar"
                local arCmd = { arBin, "rcs", archivePath }
                for _, o in ipairs(objs) do arCmd[#arCmd + 1] = o end
                ctx.exec(arCmd, { cwd = ctx.src, log = ctx.log })
                targetBlocks[#targetBlocks + 1] = string.format([[
if(NOT TARGET %s)
  add_library(%s STATIC IMPORTED)
  set_target_properties(%s PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/lib%s.a"
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
    INTERFACE_LINK_LIBRARIES "%s"
  )
endif()]], tgt, tgt, tgt, libBase, table.concat(util.uniq(ifaceDeps), ";"))
            end
            atomic.write_pkgconfig({
                prefix = ctx.prefix,
                name = libBase,
                description = "Abseil " .. item.name .. " library (gcpkg cc build)",
                version = projVer,
                requires = util.uniq(pcRequires),
                libs = { libBase },
                libs_private = { "-lpthread" },
                cflags = "-I${includedir}",
            })
        else
            targetBlocks[#targetBlocks + 1] = string.format([[
if(NOT TARGET %s)
  add_library(%s INTERFACE IMPORTED)
  set_target_properties(%s PROPERTIES
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
    INTERFACE_LINK_LIBRARIES "%s"
  )
endif()]], tgt, tgt, tgt, table.concat(util.uniq(ifaceDeps), ";"))
            atomic.write_pkgconfig({
                prefix = ctx.prefix,
                name = libBase,
                description = "Abseil " .. item.name .. " header-only target (gcpkg cc build)",
                version = projVer,
                requires = util.uniq(pcRequires),
                cflags = "-I${includedir}",
            })
        end
    end

    fs.write(util.join(cmakeDir, "gcpkg-libs.txt"), table.concat(ledgerLines, "\n") .. (#ledgerLines > 0 and "\n" or ""))
    fs.write(util.join(cmakeDir, "absl_" .. mod .. "Targets.cmake"),
        'get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n\n' ..
        table.concat(targetBlocks, "\n\n") .. "\n")

    local cfgDepLines = {}
    for _, d in ipairs(directDeps) do
        cfgDepLines[#cfgDepLines + 1] = string.format(
            '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_ABSL_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
            d.mod, d.pkg, d.key, d.pkg, cmake_escape(d.cfg_dir)
        )
    end
    fs.write(util.join(cmakeDir, "absl_" .. mod .. "Config.cmake"),
        "get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_ABSL_" .. mod .. "_LOADED)\n" ..
        "if(NOT _gcpkg_loaded)\n" ..
        "  set_property(GLOBAL PROPERTY _GCPKG_ABSL_" .. mod .. "_LOADED TRUE)\n" ..
        "  include(CMakeFindDependencyMacro)\n" ..
        "  if(NOT TARGET Threads::Threads)\n    find_dependency(Threads)\n  endif()\n" ..
        table.concat(cfgDepLines, "\n") .. "\n" ..
        '  include("${CMAKE_CURRENT_LIST_DIR}/absl_' .. mod .. 'Targets.cmake")\n' ..
        "endif()\n")
    fs.write(util.join(cmakeDir, "absl_" .. mod .. "ConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], projVer))

    local sortedLibs = read_sorted_libs(ctx.prefix, mod)
    if #sortedLibs == 0 then
        return { includes = {}, libdirs = {}, libs = {}, binaries = {} }
    end
    return {
        includes = {},
        libdirs = { libDir },
        libs = sortedLibs,
        link_flags = { "-lpthread" },
        binaries = {},
    }
end

-- Atomic module port factory for all 22 Abseil modules (16 compiled + 6 header-only).
-- All static metadata (port, version, version_range, license, homepage,
-- description, abi_surface, stdlib_support, source, dependencies) lives in
-- each subport's sibling `features.yaml`.
function M.module_port(opts)
    local mod = assert(opts.mod, "abseil module_port requires mod")
    local subdir = opts.subdir or mod
    local filterMode = opts.target_filter or "all"

    local portDef = recipe.cmake {
        pre_build = function(ctx)
        fs = ctx.fs
            local portName = ctx.name
            local projVer, sover = read_upstream_meta(ctx)
            local subCm = util.join(ctx.src, "absl", subdir, "CMakeLists.txt")
            assert(fs.isfile(subCm), "gcpkg: " .. portName .. ": missing upstream " .. subCm)

            local localTargets = scan_local_targets(subCm, filterMode)
            local directDeps = collect_absl_deps(ctx, ctx.dependencies)
            local allDeps = collect_absl_deps(ctx, ctx.all_dependencies)
            local headersDep = atomic.find_dep(ctx, "abseil/headers")
            assert(headersDep and headersDep.prefix, "gcpkg: " .. portName .. ": missing abseil/headers dependency")
            local headersInc = cmake_escape(util.join(headersDep.prefix, "include"))

            local depFindLines = {}
            local cfgDepLines = {}
            for _, d in ipairs(directDeps) do
                local dirEsc = cmake_escape(d.cfg_dir)
                depFindLines[#depFindLines + 1] = string.format(
                    'get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_ABSL_%s_LOADED)\nif(NOT _dep_loaded)\n  find_package(%s CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\nendif()',
                    d.mod, d.pkg, dirEsc
                )
                cfgDepLines[#cfgDepLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_ABSL_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    d.mod, d.pkg, d.key, d.pkg, dirEsc
                )
            end

            -- Build relocatable $ORIGIN-based INSTALL_RPATH covering intra-module and
            -- cross-module atomic store prefixes (zero absolute host store paths in RUNPATH,
            -- so shared Abseil migrates across store paths without needing patchelf).
            local rpathEntries = { "$ORIGIN" }
            local appleRpathEntries = { "@loader_path" }
            for _, d in ipairs(allDeps) do
                if d.mod ~= "headers" and d.key then
                    rpathEntries[#rpathEntries + 1] = "$ORIGIN/../../" .. d.key .. "/lib"
                    appleRpathEntries[#appleRpathEntries + 1] = "@loader_path/../../" .. d.key .. "/lib"
                end
            end
            local rpathStr = table.concat(rpathEntries, ";")
            local appleRpathStr = table.concat(appleRpathEntries, ";")

            local localSetStr = table.concat(localTargets, ";")
            local filterBlock = ""
            if filterMode == "exclude_cord" then
                filterBlock = [[
  if(_chk_NAME MATCHES "^cord($|_|z)")
    return()
  endif()
]]
            elseif filterMode == "only_cord" then
                filterBlock = [[
  if(NOT _chk_NAME MATCHES "^cord($|_|z)")
    return()
  endif()
]]
            end

            local cm = string.format([=[
cmake_minimum_required(VERSION 3.16)
if(POLICY CMP0141)
  cmake_policy(SET CMP0141 NEW)
endif()

project(absl_%s LANGUAGES CXX VERSION %s)
set(absl_VERSION "${PROJECT_VERSION}")
set(ABSL_SOVERSION "%s")

set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")
set(CMAKE_INSTALL_RPATH "%s")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "%s")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

option(ABSL_ENABLE_INSTALL "Enable install rule" ON)
option(ABSL_PROPAGATE_CXX_STD "Propagate C++ standard to targets" ON)
option(ABSL_USE_SYSTEM_INCLUDES "Mark Abseil headers as SYSTEM includes" OFF)
option(ABSL_MSVC_STATIC_RUNTIME "Link static runtime libraries" OFF)
option(ABSL_BUILD_TESTING "Build Abseil tests" OFF)
option(ABSL_BUILD_TEST_HELPERS "Build Abseil test helpers" OFF)
option(ABSL_BUILD_MONOLITHIC_SHARED_LIBS "Build monolithic shared lib" OFF)

list(APPEND CMAKE_MODULE_PATH
  "${CMAKE_CURRENT_LIST_DIR}/CMake"
  "${CMAKE_CURRENT_LIST_DIR}/absl/copts"
)

include(CMakePackageConfigHelpers)
include(GNUInstallDirs)
find_package(Threads REQUIRED)

# Import already-installed atomic Abseil dependencies from gcpkg store.
%s

# Use pinned options.h from abseil/headers FIRST, falling back to source tree only at build time.
list(APPEND ABSL_COMMON_INCLUDE_DIRS "%s" "${CMAKE_CURRENT_SOURCE_DIR}")

if("${CMAKE_CXX_COMPILER_ID}" MATCHES "Clang")
  set(ABSL_USING_CLANG ON)
else()
  set(ABSL_USING_CLANG OFF)
endif()

if(NOT DEFINED ABSL_INTERNAL_CXX_STD_FEATURE)
  if(ABSL_INTERNAL_AT_LEAST_CXX20)
    set(ABSL_INTERNAL_CXX_STD_FEATURE cxx_std_20)
  elseif(ABSL_INTERNAL_AT_LEAST_CXX17)
    set(ABSL_INTERNAL_CXX_STD_FEATURE cxx_std_17)
  else()
    set(ABSL_INTERNAL_CXX_STD_FEATURE cxx_std_14)
  endif()
endif()

include(AbseilDll)
include(AbseilHelpers)

set(_GCPKG_LOCAL_TARGETS "%s")
set(_GCPKG_LIBS_LEDGER "${CMAKE_BINARY_DIR}/.gcpkg-absl-libs.txt")
file(WRITE "${_GCPKG_LIBS_LEDGER}" "")

# Thin wrapper around upstream's real absl_cc_library:
#   1. Filters strings vs cord targets when splitting absl/strings/CMakeLists.txt.
#   2. Resolves any cross-module header-only forward refs to imported absl::headers.
#   3. Always includes absl::headers so generated .pc files carry canonical include path.
#   4. Records compiled targets + intra-module deps for dynamic topological link export.
function(absl_cc_library)
  cmake_parse_arguments(_chk "DISABLE_INSTALL;PUBLIC;TESTONLY" "NAME" "HDRS;SRCS;COPTS;DEFINES;LINKOPTS;DEPS" ${ARGN})
  if(_chk_TESTONLY AND NOT (BUILD_TESTING AND ABSL_BUILD_TESTING))
    return()
  endif()
%s
  set(_rewritten_deps "absl::headers")
  set(_local_deps "")
  foreach(_dep IN LISTS _chk_DEPS)
    if(_dep MATCHES "^absl::(.+)$")
      set(_t "${CMAKE_MATCH_1}")
      list(FIND _GCPKG_LOCAL_TARGETS "${_t}" _idx)
      if(NOT _idx EQUAL -1)
        list(APPEND _rewritten_deps "${_dep}")
        list(APPEND _local_deps "${_t}")
      elseif(TARGET "${_dep}")
        list(APPEND _rewritten_deps "${_dep}")
      else()
        # Header-only target from a sibling/higher module: headers come from absl::headers.
        list(APPEND _rewritten_deps "absl::headers")
      endif()
    else()
      list(APPEND _rewritten_deps "${_dep}")
    endif()
  endforeach()
  list(REMOVE_DUPLICATES _rewritten_deps)

  set(_fwd_args NAME "${_chk_NAME}")
  if(_chk_PUBLIC)
    list(APPEND _fwd_args PUBLIC)
  endif()
  if(_chk_DISABLE_INSTALL)
    list(APPEND _fwd_args DISABLE_INSTALL)
  endif()
  if(_chk_HDRS)
    list(APPEND _fwd_args HDRS ${_chk_HDRS})
  endif()
  if(_chk_SRCS)
    list(APPEND _fwd_args SRCS ${_chk_SRCS})
  endif()
  if(_chk_COPTS)
    list(APPEND _fwd_args COPTS ${_chk_COPTS})
  endif()
  if(_chk_DEFINES)
    list(APPEND _fwd_args DEFINES ${_chk_DEFINES})
  endif()
  if(_chk_LINKOPTS)
    list(APPEND _fwd_args LINKOPTS ${_chk_LINKOPTS})
  endif()
  list(APPEND _fwd_args DEPS ${_rewritten_deps})

  _absl_cc_library(${_fwd_args})

  # Check if upstream created a compiled (non-INTERFACE) target and record it.
  if(TARGET "${_chk_NAME}")
    get_target_property(_ttype "${_chk_NAME}" TYPE)
    if(NOT _ttype STREQUAL "INTERFACE_LIBRARY")
      string(REPLACE ";" " " _ldeps_str "${_local_deps}")
      file(APPEND "${_GCPKG_LIBS_LEDGER}" "${_chk_NAME} ${_ldeps_str}\n")
    endif()
  endif()
endfunction()

# Execute ONLY this module's upstream CMakeLists.txt!
add_subdirectory(absl/%s)

# Ensure `<prefix>/include` exists so CMake's imported-target include check always passes
# (all actual Abseil headers are installed once by `abseil/headers` with zero duplication).
install(DIRECTORY DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")

install(EXPORT absl_%sTargets
  NAMESPACE absl::
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/absl_%s"
)

file(WRITE "${CMAKE_BINARY_DIR}/absl_%sConfig.cmake" [==[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_ABSL_%s_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_ABSL_%s_LOADED TRUE)
  include(CMakeFindDependencyMacro)
  if(NOT TARGET Threads::Threads)
    find_dependency(Threads)
  endif()
%s
  include("${CMAKE_CURRENT_LIST_DIR}/absl_%sTargets.cmake")
endif()
]==])
install(FILES "${CMAKE_BINARY_DIR}/absl_%sConfig.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/absl_%s"
)

write_basic_package_version_file(
  "${CMAKE_BINARY_DIR}/absl_%sConfigVersion.cmake"
  VERSION ${PROJECT_VERSION}
  COMPATIBILITY AnyNewerVersion
)
install(FILES "${CMAKE_BINARY_DIR}/absl_%sConfigVersion.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/absl_%s"
)
install(FILES "${_GCPKG_LIBS_LEDGER}"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/absl_%s"
  RENAME "gcpkg-libs.txt"
)
]=],
                mod, projVer, sover,
                rpathStr, appleRpathStr,
                table.concat(depFindLines, "\n"),
                headersInc,
                localSetStr,
                filterBlock,
                subdir,
                mod, mod,
                mod, mod, mod, table.concat(cfgDepLines, "\n"), mod,
                mod, mod,
                mod, mod, mod,
                mod
            )
            fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
        end,
        cmake = {
            generator = "Ninja",
            defines = function()
                local f = _lazy_profile(ctx)
                return {
                    ABSL_INTERNAL_AT_LEAST_CXX17 = tri_flag(f.cxx17_capable),
                    ABSL_INTERNAL_AT_LEAST_CXX20 = tri_flag(f.cxx20_capable),
                    BUILD_TESTING = "OFF",
                    ABSL_BUILD_TESTING = "OFF",
                }
            end,
        },
        exports = function(ctx)
            local libs = read_sorted_libs(ctx.prefix, mod)
            if #libs == 0 then
                return {
                    includes = {},
                    libdirs = {},
                    libs = {},
                    binaries = {},
                }
            end
            return {
                includes = {},
                libdirs = { "@LIBDIR@" },
                libs = libs,
                link_flags = { "-lpthread" },
                binaries = {},
            }
        end,
    }

    local cmakeBuild = portDef.build
    portDef.resolve_inputs = M.resolve_inputs
    portDef.build = function(ctx)
        fs = ctx.fs
        fs = ctx.fs
        local on = ctx.features and ctx.features.enabled or {}
        local osCh = channels.selected_os_feature(on, ctx.ports)
        if osCh then
            return install_via_channel(ctx, mod, osCh)
        end
        if on["vcpkg"] then
            return install_via_channel(ctx, mod, "vcpkg")
        end
        if on["cc"] then
            return build_via_cc(ctx, mod, subdir, filterMode)
        end
        return cmakeBuild(ctx)
    end
    return portDef
end

function M.resolve_inputs(ctx)
    if ctx.has and ctx.has("plugins/recipe") then
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end
end

return M
