-- Shared atomic port factory for MbedTLS (3.x).
--
-- Supported upstream version range: 3.4.0 .. 3.99.99 (default 3.6.2).
-- Design principles:
--   1. True atomic compilation: each subport compiles ONLY its own upstream
--      source list (`src_crypto`, `src_x509`, `src_tls`) parsed dynamically
--      from `library/CMakeLists.txt` -- zero full-repo rebuilds, zero
--      `post_install` `rm` hacks.
--   2. Canonical single-owner headers: `mbedtls--mbed-tls/crypto` owns
--      `include/mbedtls/*.h`, `include/psa/*.h`, and `include/everest/`.
--      `x509` and `tls` reuse them via imported `MbedTLS::mbedcrypto`.
--   3. Upstream fidelity: dynamically extracts `PROJECT_VERSION` from root
--      `CMakeLists.txt` and per-library `SOVERSION` (`16`/`7`/`21` in 3.6.2)
--      from `library/CMakeLists.txt`; preserves `MbedTLS::*` CMake targets,
--      `GLOBAL PROPERTY` re-entry guards, pkg-config `.pc` files, and
--      relocatable `$ORIGIN` cross-prefix RPATHs.
--   4. Pure C ABI (`abi_surface = "c"`): `libc++` and `libstdc++` C++
--      consumers share the same store slot with zero duplicate builds.
--   5. Multi-build-mode & multi-channel: supports `[cmake]` (default), `[cc]`
--      (zero-CMake Clang+LLD build), `[static]`/`[shared]`, and pluggable
--      install-channel ports (`[system]`, `[apt]`, `[dnf]`, `[brew]`,
--      `[pacman]`, `[vcpkg]`).

local util = require("gcpkg.util")
local recipe, fs, atomic, cc, channels
local function _bind_ctx(ctx)
    fs = ctx.fs
    recipe = ctx.has and ctx.has("plugins/recipe") and ctx.use("plugins/recipe") or nil
    atomic = recipe and recipe.atomic or nil
    cc = ctx.has and ctx.has("plugins/systems/cc") and ctx.use("plugins/systems/cc") or nil
    channels = {
        selected_os_feature = function()
            if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then return ctx.mode end
            return nil
        end,
        resolve = function(name)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                return ctx.use(ctx.mode_def.channel.provider)
            end
            return ctx.use("plugins/channels/" .. tostring(name))
        end,
        install_pkg = function(c, spec)
            if recipe and recipe.install_channel then return recipe.install_channel(c) end
            local ch = c.use(c.mode_def.channel.provider)
            return (ch.install or ch.install_pkg)(c, spec or c.mode_def.channel, { version_range = c.doc and c.doc.version_range })
        end,
    }
end

local M = {}

M.CHANNEL_PACKAGES = {
    apt = "libmbedtls-dev",
    dnf = "mbedtls-devel",
    brew = "mbedtls",
    pacman = "mbedtls",
    apk = "mbedtls-dev",
    zypper = "mbedtls-devel",
    vcpkg = "mbedtls",
}

local function check_ver_range(ctx, ver)
    local lo, hi = tostring(ctx.version_range or ""):match("^(.-)%.%.(.+)$")
    if lo and hi and lo ~= "" and hi ~= "" then
        atomic.check_version_range(ctx.name, ver, lo, hi)
    end
end

local function cmake_escape(p)
    return tostring(p):gsub("\\", "/")
end

-- Extract upstream VERSION, per-module source lists, and per-library SOVERSIONs
-- directly from upstream CMakeLists.txt + library/CMakeLists.txt.
local function read_upstream_meta(ctx, portName)
    local rootCm = fs.read(util.join(ctx.src, "CMakeLists.txt")) or ""
    local libCm = fs.read(util.join(ctx.src, "library", "CMakeLists.txt")) or ""

    local ver = rootCm:match('project%s*%(%s*"Mbed TLS"[^%)]*VERSION%s+([%d%.]+)')
        or rootCm:match("VERSION%s+(%d+%.%d+%.%d+)")
        or assert(ctx.version, portName .. ": missing version in features.yaml")
    check_ver_range(ctx, ver)

    local function parse_src_list(varName)
        local block = libCm:match("set%s*%(%s*" .. varName .. "%s+(.-)%)")
        assert(block, "gcpkg: " .. portName .. ": failed to parse set(" .. varName .. " ...) from library/CMakeLists.txt")
        local files = {}
        local cleaned = block:gsub("#[^\r\n]*", "")
        for tok in cleaned:gmatch("%S+") do
            tok = tok:gsub('^"(.*)"$', "%1")
            if tok:match("%.c$") then
                files[#files + 1] = tok
            end
        end
        assert(#files > 0, "gcpkg: " .. portName .. ": empty source list for " .. varName)
        return files
    end

    local function parse_sover(targetVar, fallback)
        local pat = "set_target_properties%s*%(%s*%${" .. targetVar .. "}%s+PROPERTIES[^%)]*SOVERSION%s+(%d+)"
        return libCm:match(pat) or fallback
    end

    local function parse_3rdparty_srcs(relDir, relCm)
        local txt = fs.read(util.join(ctx.src, relDir, relCm)) or ""
        local block = txt:match("add_library%s*%(%s*%S+%s+(.-)%)") or ""
        local files = {}
        for tok in block:gsub("#[^\r\n]*", ""):gmatch("%S+") do
            tok = tok:gsub('^"(.*)"$', "%1")
            if tok:match("%.c$") then
                files[#files + 1] = relDir .. "/" .. tok
            end
        end
        return files
    end

    return {
        version = ver,
        srcs = {
            crypto = parse_src_list("src_crypto"),
            x509 = parse_src_list("src_x509"),
            tls = parse_src_list("src_tls"),
        },
        sover = {
            crypto = parse_sover("mbedcrypto_target", "16"),
            x509 = parse_sover("mbedx509_target", "7"),
            tls = parse_sover("mbedtls_target", "21"),
        },
        everest_srcs = parse_3rdparty_srcs("3rdparty/everest", "CMakeLists.txt"),
        p256m_srcs = parse_3rdparty_srcs("3rdparty/p256-m", "CMakeLists.txt"),
    }
end

-- Collect installed atomic MbedTLS dependencies from ctx.dependencies / ctx.all_dependencies.
local function collect_mbed_deps(depList)
    local out = {}
    local seen = {}
    for _, dep in ipairs(depList or {}) do
        local mod = tostring(dep.name or ""):match("^mbedtls%-%-mbed%-tls/([%w_%-]+)$")
        if mod and not seen[mod] and dep.prefix then
            seen[mod] = true
            local pkg = "MbedTLS_" .. mod
            out[#out + 1] = {
                mod = mod,
                pkg = pkg,
                prefix = dep.prefix,
                key = util.basename(dep.prefix),
                cfg_dir = util.join(dep.prefix, "lib", "cmake", pkg),
            }
        end
    end
    return out
end

-- Install MbedTLS via an OS or foreign install-channel port (scope=system).
local function install_via_channel(ctx, mod, libName, chName)
    if chName == "vcpkg" then
        local m = channels.resolve("vcpkg", M.CHANNEL_PACKAGES.vcpkg, {
            store = ctx.store, ports = ctx.ports, log = ctx.log, env = ctx.env,
        })
        return {
            scope = "system",
            system_effects = { "vcpkg:" .. M.CHANNEL_PACKAGES.vcpkg },
            includes = m.includes or {},
            libdirs = m.libdirs or {},
            libs = m.libs or { libName },
            link_flags = m.link_flags or {},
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
        system_effects = res.system_effects or { tostring(chName) .. ":" .. tostring(res.package or "mbedtls") },
        includes = res.includes or ((mod == "crypto" and pfx) and { util.join(pfx, "include") } or {}),
        libdirs = res.libdirs or (pfx and { util.join(pfx, "lib") } or {}),
        libs = { libName },
        link_flags = {},
        binaries = {},
    }
end

-- Copy directory of header files recursively (used in [cc] zero-CMake mode for crypto).
local function copy_headers_dir(srcDir, dstDir)
    fs.mkdirs(dstDir)
    for _, entry in ipairs(fs.listdir(srcDir) or {}) do
        local sp = util.join(srcDir, entry)
        local dp = util.join(dstDir, entry)
        if fs.isdir(sp) then
            copy_headers_dir(sp, dp)
        elseif entry:match("%.h$") then
            fs.write(dp, assert(fs.read(sp), "failed reading header " .. sp))
        end
    end
end

-- Zero-CMake direct Clang+LLD build mode (`[cc]` feature).
local function build_via_cc(ctx, opts)
    local mod = opts.mod
    local libName = opts.lib_name
    local portName = ctx.name
    local meta = read_upstream_meta(ctx, portName)
    local projVer = meta.version
    local sover = meta.sover[mod]
    local on = ctx.features and ctx.features.enabled or {}
    local isShared = on["shared"] == true
    local usePthread = ctx.options and ctx.options.defines and tostring(ctx.options.defines.LINK_WITH_PTHREAD or ""):upper() == "ON"

    local directDeps = collect_mbed_deps(ctx.dependencies)
    local allDeps = collect_mbed_deps(ctx.all_dependencies)

    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    local cmakeDir = util.join(libDir, "cmake", "MbedTLS_" .. mod)
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)
    fs.mkdirs(cmakeDir)

    local cIncDirs = {
        util.join(ctx.src, "library"),
    }
    if mod == "crypto" then
        cIncDirs[#cIncDirs + 1] = util.join(ctx.src, "include")
        cIncDirs[#cIncDirs + 1] = util.join(ctx.src, "3rdparty", "everest", "include")
        cIncDirs[#cIncDirs + 1] = util.join(ctx.src, "3rdparty", "everest", "include", "everest")
        cIncDirs[#cIncDirs + 1] = util.join(ctx.src, "3rdparty", "everest", "include", "everest", "kremlib")
        cIncDirs[#cIncDirs + 1] = util.join(ctx.src, "3rdparty", "p256-m")
        cIncDirs[#cIncDirs + 1] = util.join(ctx.src, "3rdparty", "p256-m", "p256-m")
        copy_headers_dir(util.join(ctx.src, "include", "mbedtls"), util.join(incDir, "mbedtls"))
        copy_headers_dir(util.join(ctx.src, "include", "psa"), util.join(incDir, "psa"))
        if fs.isdir(util.join(ctx.src, "3rdparty", "everest", "include", "everest")) then
            copy_headers_dir(util.join(ctx.src, "3rdparty", "everest", "include", "everest"), util.join(incDir, "everest"))
        end
    else
        local cryptoDep = atomic.find_dep(ctx, "mbedtls--mbed-tls/crypto")
        assert(cryptoDep and cryptoDep.prefix, "gcpkg: " .. portName .. "[cc]: missing mbedtls--mbed-tls/crypto dependency")
        cIncDirs[#cIncDirs + 1] = util.join(cryptoDep.prefix, "include")
    end

    local cflags = { "-std=c99", "-O2", "-fPIC", "-Wall", "-Wextra" }
    local rpathArgs = { "-Wl,-rpath,$ORIGIN" }
    for _, d in ipairs(allDeps) do
        rpathArgs[#rpathArgs + 1] = "-Wl,-rpath,$ORIGIN/../../" .. d.key .. "/lib"
    end

    local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
    local arBin = (ctx.compiler and ctx.compiler.ar) or (ctx.env and ctx.env.AR) or "ar"

    local function build_one_lib(name, relSrcs, libSover, linkDeps, extraInc)
        local outSub = util.join(ctx.build_dir, "cc_" .. name)
        fs.mkdirs(outSub)
        local fullSrcs = {}
        for _, s in ipairs(relSrcs) do
            fullSrcs[#fullSrcs + 1] = util.join(ctx.src, s)
        end
        local incAll = {}
        for _, d in ipairs(cIncDirs) do incAll[#incAll + 1] = d end
        for _, d in ipairs(extraInc or {}) do incAll[#incAll + 1] = d end

        local objs = cc.compile {
            sources = fullSrcs,
            includes = incAll,
            flags = cflags,
            cxx = false,
            outdir = outSub,
            cwd = ctx.src,
            compiler = ccBin,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = portName .. ":" .. name,
        }

        if isShared then
            local soFull = libSover and ("lib" .. name .. ".so." .. projVer) or ("lib" .. name .. ".so")
            local soSoname = libSover and ("lib" .. name .. ".so." .. libSover) or ("lib" .. name .. ".so")
            local soPath = util.join(libDir, soFull)
            local lcmd = { ccBin, "-shared", "-fuse-ld=lld", "-Wl,-soname," .. soSoname, "-o", soPath }
            for _, rp in ipairs(rpathArgs) do lcmd[#lcmd + 1] = rp end
            for _, o in ipairs(objs) do lcmd[#lcmd + 1] = o end
            lcmd[#lcmd + 1] = "-L" .. libDir
            for _, ld in ipairs(ctx.libdirs or {}) do lcmd[#lcmd + 1] = "-L" .. ld end
            for _, l in ipairs(linkDeps or {}) do lcmd[#lcmd + 1] = "-l" .. l end
            if usePthread then lcmd[#lcmd + 1] = "-lpthread" end
            ctx.exec(lcmd, { cwd = ctx.src, log = ctx.log })
            if libSover then
                fs.symlink(soFull, util.join(libDir, soSoname))
                fs.symlink(soSoname, util.join(libDir, "lib" .. name .. ".so"))
            end
            return soFull, soSoname
        else
            local archivePath = util.join(libDir, "lib" .. name .. ".a")
            local arCmd = { arBin, "rcs", archivePath }
            for _, o in ipairs(objs) do arCmd[#arCmd + 1] = o end
            ctx.exec(arCmd, { cwd = ctx.src, log = ctx.log })
            return "lib" .. name .. ".a", nil
        end
    end

    local targetBlocks = {}
    local function add_target_block(tgtName, fileName, soname, ifaceLinks)
        local kind = isShared and "SHARED" or "STATIC"
        local extra = soname and ('    IMPORTED_SONAME "' .. soname .. '"\n') or ""
        local linkProp = (#ifaceLinks > 0) and ('    INTERFACE_LINK_LIBRARIES "' .. table.concat(ifaceLinks, ";") .. '"\n') or ""
        targetBlocks[#targetBlocks + 1] = string.format([[
if(NOT TARGET MbedTLS::%s)
  add_library(MbedTLS::%s %s IMPORTED)
  set_target_properties(MbedTLS::%s PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
%s    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
%s  )
endif()]], tgtName, tgtName, kind, tgtName, fileName, extra, linkProp)
    end

    local libSrcs = {}
    for _, f in ipairs(meta.srcs[mod]) do
        libSrcs[#libSrcs + 1] = "library/" .. f
    end

    local exportedLibs = {}
    if mod == "crypto" then
        local evFile, evSo = build_one_lib("everest", meta.everest_srcs, nil, {}, nil)
        local p2File, p2So = build_one_lib("p256m", meta.p256m_srcs, nil, {}, nil)
        local crFile, crSo = build_one_lib("mbedcrypto", libSrcs, sover, { "everest", "p256m" }, nil)
        add_target_block("everest", evFile, evSo, {})
        add_target_block("p256m", p2File, p2So, {})
        local crLinks = { "MbedTLS::everest", "MbedTLS::p256m" }
        if usePthread then crLinks[#crLinks + 1] = "Threads::Threads" end
        add_target_block("mbedcrypto", crFile, crSo, crLinks)
        exportedLibs = { "mbedcrypto", "everest", "p256m" }
    elseif mod == "x509" then
        local xFile, xSo = build_one_lib("mbedx509", libSrcs, sover, { "mbedcrypto" }, nil)
        local xLinks = { "MbedTLS::mbedcrypto" }
        if usePthread then xLinks[#xLinks + 1] = "Threads::Threads" end
        add_target_block("mbedx509", xFile, xSo, xLinks)
        exportedLibs = { "mbedx509" }
    elseif mod == "tls" then
        local tFile, tSo = build_one_lib("mbedtls", libSrcs, sover, { "mbedx509", "mbedcrypto" }, nil)
        local tLinks = { "MbedTLS::mbedx509", "MbedTLS::mbedcrypto" }
        if usePthread then tLinks[#tLinks + 1] = "Threads::Threads" end
        add_target_block("mbedtls", tFile, tSo, tLinks)
        exportedLibs = { "mbedtls" }
    end

    -- Write pkg-config .pc file
    local pcReqs = {}
    if mod == "x509" then pcReqs = { "mbedcrypto" }
    elseif mod == "tls" then pcReqs = { "mbedx509", "mbedcrypto" }
    end
    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = libName,
        description = (ctx.description or ("MbedTLS " .. mod)) .. " (gcpkg cc build)",
        version = projVer,
        requires = pcReqs,
        libs = exportedLibs,
        libs_private = usePthread and { "-lpthread" } or {},
        cflags = mod == "crypto" and "-I${includedir}" or "",
    })

    -- Write CMake Targets, Config (with GLOBAL PROPERTY re-entry guard), and ConfigVersion
    fs.write(util.join(cmakeDir, "MbedTLS_" .. mod .. "Targets.cmake"),
        'get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n\n' ..
        table.concat(targetBlocks, "\n\n") .. "\n")

    local cfgDepLines = {}
    for _, d in ipairs(directDeps) do
        cfgDepLines[#cfgDepLines + 1] = string.format(
            '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_MBEDTLS_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
            d.mod, d.pkg, d.key, d.pkg, cmake_escape(d.cfg_dir)
        )
    end
    fs.write(util.join(cmakeDir, "MbedTLS_" .. mod .. "Config.cmake"),
        "get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_MBEDTLS_" .. mod .. "_LOADED)\n" ..
        "if(NOT _gcpkg_loaded)\n" ..
        "  set_property(GLOBAL PROPERTY _GCPKG_MBEDTLS_" .. mod .. "_LOADED TRUE)\n" ..
        "  include(CMakeFindDependencyMacro)\n" ..
        (usePthread and "  if(NOT TARGET Threads::Threads)\n    find_dependency(Threads)\n  endif()\n" or "") ..
        table.concat(cfgDepLines, "\n") .. "\n" ..
        '  include("${CMAKE_CURRENT_LIST_DIR}/MbedTLS_' .. mod .. 'Targets.cmake")\n' ..
        "endif()\n")

    fs.write(util.join(cmakeDir, "MbedTLS_" .. mod .. "ConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], projVer))

    return {
        includes = mod == "crypto" and { incDir } or {},
        libdirs = { libDir },
        libs = exportedLibs,
        link_flags = usePthread and { "-lpthread" } or {},
        binaries = {},
    }
end

-- Atomic MbedTLS subport factory (`crypto`, `x509`, `tls`).
-- All static metadata comes from each subport's sibling `features.yaml`.
function M.module_port(opts)
    local mod = assert(opts.mod, "mbedtls module_port requires mod")
    local libName = assert(opts.lib_name, "mbedtls module_port requires lib_name")

    local function build_cmake_spec()
        return recipe.cmake {
        pre_build = function(ctx)
            local portName = ctx.name
            local meta = read_upstream_meta(ctx, portName)
            local projVer = meta.version
            local sover = meta.sover[mod]
            local directDeps = collect_mbed_deps(ctx.dependencies)
            local allDeps = collect_mbed_deps(ctx.all_dependencies)

            local depFindLines = {}
            local cfgDepLines = {}
            for _, d in ipairs(directDeps) do
                local dirEsc = cmake_escape(d.cfg_dir)
                depFindLines[#depFindLines + 1] = string.format(
                    'get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_MBEDTLS_%s_LOADED)\nif(NOT _dep_loaded)\n  find_package(%s CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\nendif()',
                    d.mod, d.pkg, dirEsc
                )
                cfgDepLines[#cfgDepLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_MBEDTLS_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    d.mod, d.pkg, d.key, d.pkg, dirEsc
                )
            end

            local rpathEntries = { "$ORIGIN" }
            local appleRpathEntries = { "@loader_path" }
            for _, d in ipairs(allDeps) do
                rpathEntries[#rpathEntries + 1] = "$ORIGIN/../../" .. d.key .. "/lib"
                appleRpathEntries[#appleRpathEntries + 1] = "@loader_path/../../" .. d.key .. "/lib"
            end
            local rpathStr = table.concat(rpathEntries, ";")
            local appleRpathStr = table.concat(appleRpathEntries, ";")

            local srcListCM = {}
            for _, f in ipairs(meta.srcs[mod]) do
                srcListCM[#srcListCM + 1] = '  "library/' .. f .. '"'
            end

            local extraTargetsCM = ""
            local targetLinkLine = ""
            local installTargets = libName
            local pcRequiresLine = ""
            local pcLibsLine = "Libs: -L\\${libdir} -l" .. libName
            local pcCflagsLine = ""
            local headerInstallCM = 'install(DIRECTORY DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")'

            if mod == "crypto" then
                local evCM, p2CM = {}, {}
                for _, f in ipairs(meta.everest_srcs) do evCM[#evCM + 1] = '  "' .. f .. '"' end
                for _, f in ipairs(meta.p256m_srcs) do p2CM[#p2CM + 1] = '  "' .. f .. '"' end
                extraTargetsCM = string.format([=[
add_library(everest
%s
)
add_library(MbedTLS::everest ALIAS everest)
target_include_directories(everest
  PUBLIC $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/3rdparty/everest/include>
         $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
         $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/3rdparty/everest/include/everest"
          "${CMAKE_CURRENT_SOURCE_DIR}/3rdparty/everest/include/everest/kremlib"
          "${CMAKE_CURRENT_SOURCE_DIR}/library"
)

add_library(p256m
%s
)
add_library(MbedTLS::p256m ALIAS p256m)
target_include_directories(p256m
  PUBLIC $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/3rdparty/p256-m>
         $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/3rdparty/p256-m/p256-m>
         $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
         $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/library"
)
]=], table.concat(evCM, "\n"), table.concat(p2CM, "\n"))
                targetLinkLine = "target_link_libraries(mbedcrypto PUBLIC MbedTLS::everest MbedTLS::p256m ${_mbed_sys_libs})"
                installTargets = "everest p256m mbedcrypto"
                pcLibsLine = "Libs: -L\\${libdir} -lmbedcrypto -leverest -lp256m"
                pcCflagsLine = "Cflags: -I\\${includedir}"
                headerInstallCM = [=[
install(DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/include/mbedtls"
  DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}"
  FILES_MATCHING PATTERN "*.h"
)
install(DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/include/psa"
  DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}"
  FILES_MATCHING PATTERN "*.h"
)
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/3rdparty/everest/include/everest")
  install(DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/3rdparty/everest/include/everest"
    DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}"
    FILES_MATCHING PATTERN "*.h"
  )
endif()
]=]
            elseif mod == "x509" then
                targetLinkLine = "target_link_libraries(mbedx509 PUBLIC MbedTLS::mbedcrypto ${_mbed_sys_libs})"
                pcRequiresLine = "Requires: mbedcrypto\n"
            elseif mod == "tls" then
                targetLinkLine = "target_link_libraries(mbedtls PUBLIC MbedTLS::mbedx509 MbedTLS::mbedcrypto ${_mbed_sys_libs})"
                pcRequiresLine = "Requires: mbedx509 mbedcrypto\n"
            end

            local configDefCM = ""
            if mod == "crypto" then
                configDefCM = [=[
foreach(_t IN ITEMS everest p256m mbedcrypto)
  if(MBEDTLS_CONFIG_FILE)
    target_compile_definitions(${_t} PUBLIC MBEDTLS_CONFIG_FILE="${MBEDTLS_CONFIG_FILE}")
  endif()
  if(MBEDTLS_USER_CONFIG_FILE)
    target_compile_definitions(${_t} PUBLIC MBEDTLS_USER_CONFIG_FILE="${MBEDTLS_USER_CONFIG_FILE}")
  endif()
endforeach()
]=]
            else
                configDefCM = string.format([=[
if(MBEDTLS_CONFIG_FILE)
  target_compile_definitions(%s PUBLIC MBEDTLS_CONFIG_FILE="${MBEDTLS_CONFIG_FILE}")
endif()
if(MBEDTLS_USER_CONFIG_FILE)
  target_compile_definitions(%s PUBLIC MBEDTLS_USER_CONFIG_FILE="${MBEDTLS_USER_CONFIG_FILE}")
endif()
]=], libName, libName)
            end

            local buildIncLine = mod == "crypto"
                and '$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>\n         $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>'
                or '$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>'

            local cm = string.format([=[
cmake_minimum_required(VERSION 3.16)
project(MbedTLS_%s LANGUAGES C VERSION %s)

include(CMakePackageConfigHelpers)
include(GNUInstallDirs)

set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

set(CMAKE_INSTALL_RPATH "%s")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "%s")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

option(LINK_WITH_PTHREAD "Explicitly link Mbed TLS library to pthread" OFF)
option(MBEDTLS_FATAL_WARNINGS "Treat compiler warnings as errors" OFF)
set(MBEDTLS_CONFIG_FILE "" CACHE FILEPATH "Mbed TLS config file override")
set(MBEDTLS_USER_CONFIG_FILE "" CACHE FILEPATH "Mbed TLS user config file")

if(MBEDTLS_FATAL_WARNINGS AND (CMAKE_C_COMPILER_ID MATCHES "Clang|GNU"))
  add_compile_options(-Werror)
endif()

set(_mbed_sys_libs "")
if(WIN32)
  list(APPEND _mbed_sys_libs ws2_32 bcrypt)
endif()
if(LINK_WITH_PTHREAD)
  find_package(Threads REQUIRED)
  list(APPEND _mbed_sys_libs Threads::Threads)
endif()

%s

%s

add_library(%s
%s
)
add_library(MbedTLS::%s ALIAS %s)
set_target_properties(%s PROPERTIES
  VERSION ${PROJECT_VERSION}
  SOVERSION %s
)
target_include_directories(%s
  PUBLIC %s
  PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/library"
          "${CMAKE_CURRENT_BINARY_DIR}"
)
%s
%s

install(TARGETS %s
  EXPORT MbedTLS_%sTargets
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)

%s

install(EXPORT MbedTLS_%sTargets
  NAMESPACE MbedTLS::
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/MbedTLS_%s"
)

file(WRITE "${CMAKE_BINARY_DIR}/MbedTLS_%sConfig.cmake" [==[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_MBEDTLS_%s_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_MBEDTLS_%s_LOADED TRUE)
  include(CMakeFindDependencyMacro)
  if(NOT TARGET Threads::Threads)
    find_dependency(Threads)
  endif()
%s
  include("${CMAKE_CURRENT_LIST_DIR}/MbedTLS_%sTargets.cmake")
endif()
]==])
install(FILES "${CMAKE_BINARY_DIR}/MbedTLS_%sConfig.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/MbedTLS_%s"
)

write_basic_package_version_file(
  "${CMAKE_BINARY_DIR}/MbedTLS_%sConfigVersion.cmake"
  VERSION ${PROJECT_VERSION}
  COMPATIBILITY SameMajorVersion
)
install(FILES "${CMAKE_BINARY_DIR}/MbedTLS_%sConfigVersion.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/MbedTLS_%s"
)

set(_pc_libs_priv "")
if(LINK_WITH_PTHREAD)
  set(_pc_libs_priv "Libs.private: -lpthread\n")
endif()
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/%s.pc" CONTENT
"prefix=${CMAKE_INSTALL_PREFIX}\nexec_prefix=\${prefix}\nlibdir=${CMAKE_INSTALL_FULL_LIBDIR}\nincludedir=${CMAKE_INSTALL_FULL_INCLUDEDIR}\n\nName: %s\nDescription: %s\nURL: %s\nVersion: ${PROJECT_VERSION}\n%s%s\n${_pc_libs_priv}%s\n")
install(FILES "${CMAKE_BINARY_DIR}/%s.pc"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/pkgconfig"
)
]=],
                mod, projVer,
                rpathStr, appleRpathStr,
                table.concat(depFindLines, "\n"),
                extraTargetsCM,
                libName, table.concat(srcListCM, "\n"),
                libName, libName,
                libName, sover,
                libName, buildIncLine,
                targetLinkLine,
                configDefCM,
                installTargets, mod,
                headerInstallCM,
                mod, mod,
                mod, mod, mod, table.concat(cfgDepLines, "\n"), mod,
                mod, mod,
                mod,
                mod, mod,
                libName, libName, ctx.description or ("MbedTLS " .. mod), ctx.homepage or "", pcRequiresLine, pcLibsLine, pcCflagsLine,
                libName
            )
            fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
        end,
        cmake = {
            generator = "Ninja",
            defines = {
                ENABLE_TESTING = "OFF",
                ENABLE_PROGRAMS = "OFF",
                MBEDTLS_FATAL_WARNINGS = "OFF",
            },
        },
        exports = {
            includes = mod == "crypto" and { "@PREFIX@/include" } or {},
            libdirs = { "@LIBDIR@" },
            libs = mod == "crypto" and { "mbedcrypto", "everest", "p256m" } or { libName },
            binaries = {},
        },
    }
    end

    return {
        resolve_inputs = function(ctx)
            if ctx.has and ctx.has("plugins/recipe") then
                return ctx.use("plugins/recipe").resolve_inputs(ctx)
            end
        end,
        build = function(ctx)
            _bind_ctx(ctx)
            local on = ctx.features and ctx.features.enabled or {}
            local osCh = channels.selected_os_feature(on, ctx.ports)
            if osCh then
                return install_via_channel(ctx, mod, libName, osCh)
            end
            if on["vcpkg"] then
                return install_via_channel(ctx, mod, libName, "vcpkg")
            end
            if on["cc"] then
                return build_via_cc(ctx, opts)
            end
            return build_cmake_spec().build(ctx)
        end,
    }
end

-- Zero-rebuild umbrella port: installs relocatable `MbedTLSConfig.cmake`
-- delegating to installed atomic `MbedTLS_crypto`, `MbedTLS_x509`, `MbedTLS_tls`.
-- All static metadata comes from `ports/mbedtls--mbed-tls/features.yaml`.
function M.umbrella_port()
    return {
        resolve_inputs = function(ctx)
            if ctx.has and ctx.has("plugins/recipe") then
                return ctx.use("plugins/recipe").resolve_inputs(ctx)
            end
        end,
        build = function(ctx)
            _bind_ctx(ctx)
            local ver = assert(ctx.version, ctx.name .. ": missing version in features.yaml")
            local cmakeDir = util.join(ctx.prefix, "lib", "cmake", "MbedTLS")
            fs.mkdirs(cmakeDir)

            local deps = collect_mbed_deps(ctx.all_dependencies)
            local order = { crypto = 1, x509 = 2, tls = 3 }
            table.sort(deps, function(a, b)
                return (order[a.mod] or 99) < (order[b.mod] or 99)
            end)

            local findLines = {}
            for _, d in ipairs(deps) do
                findLines[#findLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_MBEDTLS_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    d.mod, d.pkg, d.key, d.pkg, cmake_escape(d.cfg_dir)
                )
            end

            fs.write(util.join(cmakeDir, "MbedTLSConfig.cmake"),
                "get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_MBEDTLS_UMBRELLA_LOADED)\n" ..
                "if(NOT _gcpkg_loaded)\n" ..
                "  set_property(GLOBAL PROPERTY _GCPKG_MBEDTLS_UMBRELLA_LOADED TRUE)\n" ..
                "  include(CMakeFindDependencyMacro)\n" ..
                table.concat(findLines, "\n") .. "\n" ..
                "endif()\n")

            fs.write(util.join(cmakeDir, "MbedTLSConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], ver))

            return {
                includes = {},
                libdirs = {},
                libs = {},
                binaries = {},
            }
        end,
        exports = {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = {},
        },
    }
end

return M
