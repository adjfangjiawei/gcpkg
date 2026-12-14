-- Shared atomic port factory for Chromium BoringSSL.
--
-- Supported upstream version range: 0.20240000.0 .. 0.20999999.0 (default 0.20250114.0).
-- Design principles:
--   1. True atomic compilation directly from upstream `gen/sources.cmake`:
--      - `boringssl--google/crypto` compiles ONLY `CRYPTO_SOURCES` + `BCM_SOURCES`
--        (+ ASM sources unless `OPENSSL_NO_ASM=ON`) with `-fno-exceptions -fno-rtti`
--        (pure C ABI surface, zero C++ runtime dependency) and owns canonical
--        `include/openssl/*.h` (excluding `pki/`).
--      - `boringssl--google/ssl` compiles ONLY `SSL_SOURCES` against imported
--        `BoringSSL::crypto` (zero header duplication).
--      - `boringssl--google/pki` compiles ONLY `PKI_SOURCES` (C++17) against
--        imported `BoringSSL::crypto` and owns `include/openssl/pki/`.
--      - `boringssl--google/decrepit` compiles ONLY `DECREPIT_SOURCES` against
--        imported `BoringSSL::ssl` + `BoringSSL::crypto` (zero header duplication).
--      - Zero full-repo rebuilds, zero `post_install` `rm` hacks, zero test/Go builds.
--   2. Upstream fidelity: preserves `BORINGSSL_IMPLEMENTATION` /
--      `BORINGSSL_SHARED_LIBRARY`, `-Wa,--noexecstack`, `-fvisibility=hidden`,
--      `BoringSSL::*` + `OpenSSL::Crypto`/`OpenSSL::SSL` CMake targets,
--      `GLOBAL PROPERTY` guards, `.pc` files, and relocatable `$ORIGIN` RPATHs.
--   3. Multi-build-mode & multi-channel: `[cmake]` (default), `[cc]`
--      (zero-CMake Clang+LLD), `[static]`/`[shared]`, and pluggable install
--      channels (`[system]`, `[apt]`, `[dnf]`, `[brew]`, `[pacman]`, `[vcpkg]`).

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
    apt = "libssl-dev",
    dnf = "openssl-devel",
    brew = "boringssl",
    pacman = "boringssl",
    vcpkg = "boringssl",
}

local function check_ver_range(ctx, ver)
    local lo, hi = tostring(ctx.version_range or ""):match("^(.-)%.%.(.+)$")
    if lo and hi and lo ~= "" and hi ~= "" then
        _lazy_atomic(ctx).check_version_range(ctx.name, ver, lo, hi)
    end
end

local function cmake_escape(p)
    return tostring(p):gsub("\\", "/")
end

local function cxx_rt_lib(ctx)
    if ctx and ctx.abi and ctx.abi.cxx_stdlib == "libc++" then
        return "c++"
    end
    return "stdc++"
end

-- Parse a `set(VAR ...)` list from `gen/sources.cmake`.
local function parse_gen_sources_var(genText, varName)
    local block = genText:match("set%s*%(%s*" .. varName .. "%s+(.-)%)")
    if not block then return {} end
    local out = {}
    for tok in block:gsub("#[^\r\n]*", ""):gmatch("%S+") do
        tok = tok:gsub('^"(.*)"$', "%1")
        if tok ~= "" then out[#out + 1] = tok end
    end
    return out
end

local function collect_bssl_deps(depList)
    local out = {}
    local seen = {}
    for _, dep in ipairs(depList or {}) do
        local mod = tostring(dep.name or ""):match("^boringssl%-%-google/([%w_%-]+)$")
        if mod and not seen[mod] and dep.prefix then
            seen[mod] = true
            local pkg = "BoringSSL_" .. mod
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
        system_effects = res.system_effects or { tostring(chName) .. ":" .. tostring(res.package or "boringssl") },
        includes = res.includes or (((mod == "crypto" or mod == "pki") and pfx) and { util.join(pfx, "include") } or {}),
        libdirs = res.libdirs or (pfx and { util.join(pfx, "lib") } or {}),
        libs = { libName },
        link_flags = { "-lpthread" },
        binaries = {},
    }
end

local function copy_tree(srcDir, dstDir, skipSubdir)
    fs.mkdirs(dstDir)
    for _, entry in ipairs(fs.listdir(srcDir) or {}) do
        if entry ~= skipSubdir then
            local sp = util.join(srcDir, entry)
            local dp = util.join(dstDir, entry)
            if fs.isdir(sp) then
                copy_tree(sp, dp, nil)
            elseif entry:match("%.h$") then
                fs.write(dp, assert(fs.read(sp), "failed reading " .. sp))
            end
        end
    end
end

-- Zero-CMake direct Clang+LLD build mode (`[cc]` feature).
local function build_via_cc(ctx, opts)
    local mod = opts.mod
    local libName = opts.lib_name
    local portName = ctx.name
    local ver = assert(ctx.version, portName .. ": missing version in features.yaml")
    check_ver_range(ctx, ver)

    local defs = (ctx.options and ctx.options.defines) or {}
    local noAsm = tostring(defs.OPENSSL_NO_ASM or ""):upper()
    local disableAsm = (noAsm == "ON" or noAsm == "TRUE" or noAsm == "1")
    local smallVal = tostring(defs.OPENSSL_SMALL or ""):upper()
    local isSmall = (smallVal == "ON" or smallVal == "TRUE" or smallVal == "1")

    local on = ctx.features and ctx.features.enabled or {}
    local isShared = on["shared"] == true

    local genText = assert(fs.read(util.join(ctx.src, "gen", "sources.cmake")),
        "gcpkg: " .. portName .. "[cc]: missing gen/sources.cmake")

    local directDeps = collect_bssl_deps(ctx.dependencies)
    local allDeps = collect_bssl_deps(ctx.all_dependencies)

    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    local cmakeDir = util.join(libDir, "cmake", "BoringSSL_" .. mod)
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)
    fs.mkdirs(cmakeDir)

    local rawSrcs = {}
    local function add_var(vname)
        for _, f in ipairs(parse_gen_sources_var(genText, vname)) do
            local full = util.join(ctx.src, f)
            if fs.isfile(full) then rawSrcs[#rawSrcs + 1] = full end
        end
    end

    local incDirs = { util.join(ctx.src, "include"), ctx.src }
    local linkDirs = {}
    local linkLibs = {}
    local ifaceLinks = {}
    local pcReqs = {}
    local pcCflags = ""
    local pcExtraLibs = ""
    local cxxRt = cxx_rt_lib(ctx)
    local needCxxLink = (mod ~= "crypto")

    if mod == "crypto" then
        add_var("CRYPTO_SOURCES")
        add_var("BCM_SOURCES")
        if not disableAsm then
            add_var("CRYPTO_SOURCES_ASM")
            add_var("BCM_SOURCES_ASM")
        end
        copy_tree(util.join(ctx.src, "include", "openssl"), util.join(incDir, "openssl"), "pki")
        ifaceLinks[#ifaceLinks + 1] = "Threads::Threads"
        pcCflags = "-I${includedir}"
        pcExtraLibs = "pthread"
    elseif mod == "ssl" then
        local cr = atomic.find_dep(ctx, "boringssl--google/crypto")
        assert(cr and cr.prefix, "gcpkg: boringssl--google/ssl[cc]: missing crypto")
        add_var("SSL_SOURCES")
        incDirs[#incDirs + 1] = util.join(cr.prefix, "include")
        linkDirs[#linkDirs + 1] = util.join(cr.prefix, "lib")
        linkLibs[#linkLibs + 1] = "crypto"
        ifaceLinks[#ifaceLinks + 1] = "BoringSSL::crypto"
        if not isShared then ifaceLinks[#ifaceLinks + 1] = cxxRt end
        pcReqs[#pcReqs + 1] = "boringssl_crypto"
        if not isShared then pcExtraLibs = cxxRt end
    elseif mod == "pki" then
        local cr = atomic.find_dep(ctx, "boringssl--google/crypto")
        assert(cr and cr.prefix, "gcpkg: boringssl--google/pki[cc]: missing crypto")
        add_var("PKI_SOURCES")
        incDirs[#incDirs + 1] = util.join(cr.prefix, "include")
        linkDirs[#linkDirs + 1] = util.join(cr.prefix, "lib")
        linkLibs[#linkLibs + 1] = "crypto"
        ifaceLinks[#ifaceLinks + 1] = "BoringSSL::crypto"
        if not isShared then ifaceLinks[#ifaceLinks + 1] = cxxRt end
        pcReqs[#pcReqs + 1] = "boringssl_crypto"
        pcCflags = "-I${includedir}"
        if not isShared then pcExtraLibs = cxxRt end
        copy_tree(util.join(ctx.src, "include", "openssl", "pki"), util.join(incDir, "openssl", "pki"), nil)
    elseif mod == "decrepit" then
        local cr = atomic.find_dep(ctx, "boringssl--google/crypto")
        local sl = atomic.find_dep(ctx, "boringssl--google/ssl")
        assert(cr and cr.prefix and sl and sl.prefix, "gcpkg: boringssl--google/decrepit[cc]: missing crypto/ssl")
        add_var("DECREPIT_SOURCES")
        incDirs[#incDirs + 1] = util.join(cr.prefix, "include")
        linkDirs[#linkDirs + 1] = util.join(sl.prefix, "lib")
        linkDirs[#linkDirs + 1] = util.join(cr.prefix, "lib")
        linkLibs[#linkLibs + 1] = "ssl"
        linkLibs[#linkLibs + 1] = "crypto"
        ifaceLinks[#ifaceLinks + 1] = "BoringSSL::ssl"
        ifaceLinks[#ifaceLinks + 1] = "BoringSSL::crypto"
        if not isShared then ifaceLinks[#ifaceLinks + 1] = cxxRt end
        pcReqs[#pcReqs + 1] = "boringssl_ssl"
        pcReqs[#pcReqs + 1] = "boringssl_crypto"
        if not isShared then pcExtraLibs = cxxRt end
    end

    local cSrcs, cxxSrcs, asmSrcs = {}, {}, {}
    for _, f in ipairs(rawSrcs) do
        if f:match("%.cc$") or f:match("%.cpp$") then
            cxxSrcs[#cxxSrcs + 1] = f
        elseif f:match("%.S$") or f:match("%.s$") then
            asmSrcs[#asmSrcs + 1] = f
        elseif f:match("%.c$") then
            cSrcs[#cSrcs + 1] = f
        end
    end

    local commonDefs = { "-DBORINGSSL_IMPLEMENTATION", "-D_XOPEN_SOURCE=700" }
    if isShared then commonDefs[#commonDefs + 1] = "-DBORINGSSL_SHARED_LIBRARY" end
    if disableAsm then commonDefs[#commonDefs + 1] = "-DOPENSSL_NO_ASM" end
    if isSmall then commonDefs[#commonDefs + 1] = "-DOPENSSL_SMALL" end

    local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
    local cxxBin = (ctx.compiler and ctx.compiler.cxx) or (ctx.env and ctx.env.CXX) or "clang++"
    local arBin = (_lazy_tc(ctx).bintool("ar")) or "ar"
    local objs = {}

    local function run_group(tag, files, isCxx, extraFlags)
        if #files == 0 then return end
        local fl = { "-O2", "-fPIC", "-fvisibility=hidden" }
        for _, d in ipairs(commonDefs) do fl[#fl + 1] = d end
        for _, e in ipairs(extraFlags) do fl[#fl + 1] = e end
        local odir = util.join(ctx.build_dir, "cc_" .. mod .. "_" .. tag)
        fs.mkdirs(odir)
        local compiled = _lazy_cc(ctx).compile {
            sources = files,
            includes = incDirs,
            flags = fl,
            cxx = isCxx,
            outdir = odir,
            cwd = ctx.src,
            compiler = isCxx and cxxBin or ccBin,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = portName .. ":" .. tag,
        }
        for _, o in ipairs(compiled) do objs[#objs + 1] = o end
    end

    run_group("c", cSrcs, false, { "-std=c11" })
    local cxxExtras = { "-std=c++17" }
    if mod == "crypto" then
        cxxExtras[#cxxExtras + 1] = "-fno-exceptions"
        cxxExtras[#cxxExtras + 1] = "-fno-rtti"
    end
    run_group("cxx", cxxSrcs, true, cxxExtras)
    run_group("asm", asmSrcs, false, { "-Wa,--noexecstack" })

    local outFile, soname
    if isShared then
        outFile = "lib" .. libName .. ".so.0"
        soname = outFile
        local rpathArgs = { "-Wl,-rpath,$ORIGIN" }
        for _, d in ipairs(allDeps) do
            rpathArgs[#rpathArgs + 1] = "-Wl,-rpath,$ORIGIN/../../" .. d.key .. "/lib"
        end
        local linkerBin = needCxxLink and cxxBin or ccBin
        local lcmd = util.concat({ linkerBin, "-shared" }, _lazy_tc(ctx).linker_flags(), { "-Wl,-soname," .. soname, "-o", util.join(libDir, outFile) })
        for _, rp in ipairs(rpathArgs) do lcmd[#lcmd + 1] = rp end
        for _, o in ipairs(objs) do lcmd[#lcmd + 1] = o end
        for _, ld in ipairs(linkDirs) do lcmd[#lcmd + 1] = "-L" .. ld end
        for _, l in ipairs(linkLibs) do lcmd[#lcmd + 1] = "-l" .. l end
        lcmd[#lcmd + 1] = "-lpthread"
        ctx.exec(lcmd, { cwd = ctx.src, log = ctx.log })
        fs.symlink(outFile, util.join(libDir, "lib" .. libName .. ".so"))
    else
        outFile = "lib" .. libName .. ".a"
        local arCmd = { arBin, "rcs", util.join(libDir, outFile) }
        for _, o in ipairs(objs) do arCmd[#arCmd + 1] = o end
        ctx.exec(arCmd, { cwd = ctx.src, log = ctx.log })
    end

    local pcLibs = { libName }
    if pcExtraLibs ~= "" then pcLibs[#pcLibs + 1] = pcExtraLibs end
    if isShared then pcCflags = util.trim(pcCflags .. " -DBORINGSSL_SHARED_LIBRARY") end
    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "boringssl_" .. mod,
        description = (ctx.description or ("BoringSSL " .. mod)) .. " (gcpkg cc build)",
        version = ver,
        requires = pcReqs,
        libs = pcLibs,
        cflags = pcCflags,
    })

    local kind = isShared and "SHARED" or "STATIC"
    local soProp = soname and ('    IMPORTED_SONAME "' .. soname .. '"\n') or ""
    local linkProp = (#ifaceLinks > 0) and ('    INTERFACE_LINK_LIBRARIES "' .. table.concat(ifaceLinks, ";") .. '"\n') or ""
    local defProp = isShared and '    INTERFACE_COMPILE_DEFINITIONS "BORINGSSL_SHARED_LIBRARY"\n' or ""
    local osslAlias = ""
    if mod == "crypto" then
        osslAlias = [[
if(NOT TARGET OpenSSL::Crypto)
  add_library(OpenSSL::Crypto INTERFACE IMPORTED)
  set_target_properties(OpenSSL::Crypto PROPERTIES INTERFACE_LINK_LIBRARIES "BoringSSL::crypto")
endif()
]]
    elseif mod == "ssl" then
        osslAlias = [[
if(NOT TARGET OpenSSL::SSL)
  add_library(OpenSSL::SSL INTERFACE IMPORTED)
  set_target_properties(OpenSSL::SSL PROPERTIES INTERFACE_LINK_LIBRARIES "BoringSSL::ssl")
endif()
]]
    end

    fs.write(util.join(cmakeDir, "BoringSSL_" .. mod .. "Targets.cmake"),
        'get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n\n' ..
        string.format([[
if(NOT TARGET BoringSSL::%s)
  add_library(BoringSSL::%s %s IMPORTED)
  set_target_properties(BoringSSL::%s PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
%s%s    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
%s  )
endif()
%s]], mod, mod, kind, mod, outFile, soProp, defProp, linkProp, osslAlias))

    local cfgLines = {}
    for _, d in ipairs(directDeps) do
        cfgLines[#cfgLines + 1] = string.format(
            '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_BSSL_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
            d.mod, d.pkg, d.key, d.pkg, cmake_escape(d.cfg_dir)
        )
    end
    fs.write(util.join(cmakeDir, "BoringSSL_" .. mod .. "Config.cmake"),
        "get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_BSSL_" .. mod .. "_LOADED)\n" ..
        "if(NOT _gcpkg_loaded)\n" ..
        "  set_property(GLOBAL PROPERTY _GCPKG_BSSL_" .. mod .. "_LOADED TRUE)\n" ..
        "  include(CMakeFindDependencyMacro)\n" ..
        "  if(NOT TARGET Threads::Threads)\n    find_dependency(Threads)\n  endif()\n" ..
        table.concat(cfgLines, "\n") .. "\n" ..
        '  include("${CMAKE_CURRENT_LIST_DIR}/BoringSSL_' .. mod .. 'Targets.cmake")\n' ..
        "endif()\n")
    fs.write(util.join(cmakeDir, "BoringSSL_" .. mod .. "ConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], ver))

    local expFlags = { "-lpthread" }
    if mod ~= "crypto" and not isShared then
        expFlags[#expFlags + 1] = "-l" .. cxxRt
    end
    return {
        includes = (mod == "crypto" or mod == "pki") and { incDir } or {},
        libdirs = { libDir },
        libs = { libName },
        link_flags = expFlags,
        defines = isShared and { "BORINGSSL_SHARED_LIBRARY" } or {},
        binaries = {},
    }
end

-- Atomic BoringSSL subport factory (`crypto`, `ssl`, `pki`, `decrepit`).
-- All static metadata (port, version, version_range, license, homepage,
-- description, abi_surface, stdlib_support, source, dependencies) lives in
-- each subport's sibling `features.yaml`.
function M.module_port(opts)
    local mod = assert(opts.mod, "boringssl module_port requires mod")
    local libName = assert(opts.lib_name, "boringssl module_port requires lib_name")

    local portDef = recipe.cmake {
        pre_build = function(ctx)
        fs = ctx.fs
            local portName = ctx.name
            local ver = assert(ctx.version, portName .. ": missing version in features.yaml")
            check_ver_range(ctx, ver)
            local directDeps = collect_bssl_deps(ctx.dependencies)
            local allDeps = collect_bssl_deps(ctx.all_dependencies)

            local depFindLines = {}
            local cfgDepLines = {}
            for _, d in ipairs(directDeps) do
                local dirEsc = cmake_escape(d.cfg_dir)
                depFindLines[#depFindLines + 1] = string.format(
                    'get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_BSSL_%s_LOADED)\nif(NOT _dep_loaded)\n  find_package(%s CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\nendif()',
                    d.mod, d.pkg, dirEsc
                )
                cfgDepLines[#cfgDepLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_BSSL_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    d.mod, d.pkg, d.key, d.pkg, dirEsc
                )
            end

            local rpathEntries = { "$ORIGIN" }
            local appleRpathEntries = { "@loader_path" }
            for _, d in ipairs(allDeps) do
                rpathEntries[#rpathEntries + 1] = "$ORIGIN/../../" .. d.key .. "/lib"
                appleRpathEntries[#appleRpathEntries + 1] = "@loader_path/../../" .. d.key .. "/lib"
            end

            local srcExpr = ""
            local extraOptsCM = ""
            local linkCM = ""
            local hdrInstallCM = 'install(DIRECTORY DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")'
            local aliasCM = ""
            local pcReqLine = ""
            local pcLibsExtra = ""
            local pcCflagsBase = ""

            if mod == "crypto" then
                srcExpr = "${CRYPTO_SOURCES} ${BCM_SOURCES} ${_bssl_asm}"
                extraOptsCM = [[
set(_bssl_asm "")
if(NOT OPENSSL_NO_ASM)
  enable_language(ASM)
  if(NOT WIN32)
    set(CMAKE_ASM_FLAGS "${CMAKE_ASM_FLAGS} -Wa,--noexecstack")
  endif()
  set(_bssl_asm ${CRYPTO_SOURCES_ASM} ${BCM_SOURCES_ASM})
else()
  add_compile_definitions(OPENSSL_NO_ASM)
endif()]]
                linkCM = [[
target_compile_options(crypto PRIVATE $<$<COMPILE_LANGUAGE:CXX>:-fno-exceptions -fno-rtti>)
find_package(Threads REQUIRED)
target_link_libraries(crypto PUBLIC Threads::Threads)
if(WIN32)
  target_link_libraries(crypto PUBLIC ws2_32)
endif()]]
                hdrInstallCM = [[
install(DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/include/openssl"
  DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}"
  FILES_MATCHING PATTERN "*.h"
  PATTERN "pki" EXCLUDE
)]]
                aliasCM = [[
  if(NOT TARGET OpenSSL::Crypto)
    add_library(OpenSSL::Crypto INTERFACE IMPORTED)
    set_target_properties(OpenSSL::Crypto PROPERTIES INTERFACE_LINK_LIBRARIES "BoringSSL::crypto")
  endif()]]
                pcLibsExtra = " -lpthread"
                pcCflagsBase = "-I\\${includedir}"
            elseif mod == "ssl" then
                local cxxRt = cxx_rt_lib(ctx)
                srcExpr = "${SSL_SOURCES}"
                linkCM = string.format([[
target_link_libraries(ssl PUBLIC BoringSSL::crypto)
if(NOT BUILD_SHARED_LIBS AND NOT WIN32)
  target_link_libraries(ssl PUBLIC %s)
endif()]], cxxRt)
                aliasCM = [[
  if(NOT TARGET OpenSSL::SSL)
    add_library(OpenSSL::SSL INTERFACE IMPORTED)
    set_target_properties(OpenSSL::SSL PROPERTIES INTERFACE_LINK_LIBRARIES "BoringSSL::ssl")
  endif()]]
                pcReqLine = "Requires: boringssl_crypto\n"
                pcLibsExtra = " -l" .. cxxRt
            elseif mod == "pki" then
                local cxxRt = cxx_rt_lib(ctx)
                srcExpr = "${PKI_SOURCES}"
                linkCM = string.format([[
target_link_libraries(pki PUBLIC BoringSSL::crypto)
if(NOT BUILD_SHARED_LIBS AND NOT WIN32)
  target_link_libraries(pki PUBLIC %s)
endif()
if(APPLE)
  target_compile_options(pki PRIVATE -fno-aligned-new)
endif()]], cxxRt)
                hdrInstallCM = [[
install(DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/include/openssl/pki"
  DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/openssl"
  FILES_MATCHING PATTERN "*.h"
)]]
                pcReqLine = "Requires: boringssl_crypto\n"
                pcCflagsBase = "-I\\${includedir}"
                pcLibsExtra = " -l" .. cxxRt
            elseif mod == "decrepit" then
                local cxxRt = cxx_rt_lib(ctx)
                srcExpr = "${DECREPIT_SOURCES}"
                linkCM = string.format([[
target_link_libraries(decrepit PUBLIC BoringSSL::ssl BoringSSL::crypto)
if(NOT BUILD_SHARED_LIBS AND NOT WIN32)
  target_link_libraries(decrepit PUBLIC %s)
endif()]], cxxRt)
                pcReqLine = "Requires: boringssl_ssl boringssl_crypto\n"
                pcLibsExtra = " -l" .. cxxRt
            end

            local cm = string.format([=[
cmake_minimum_required(VERSION 3.16)
project(BoringSSL_%s LANGUAGES C CXX VERSION %s)

include(CMakePackageConfigHelpers)
include(GNUInstallDirs)
include(gen/sources.cmake)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if(NOT WIN32)
  set(CMAKE_C_VISIBILITY_PRESET hidden)
  set(CMAKE_CXX_VISIBILITY_PRESET hidden)
endif()

set(CMAKE_INSTALL_RPATH "%s")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "%s")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

option(OPENSSL_NO_ASM "Disable assembly implementations" OFF)
option(OPENSSL_SMALL "Reduce code size at the expense of performance" OFF)
if(OPENSSL_SMALL)
  add_compile_definitions(OPENSSL_SMALL)
endif()

%s
%s

add_library(%s %s)
add_library(BoringSSL::%s ALIAS %s)
set_target_properties(%s PROPERTIES
  OUTPUT_NAME "%s"
  SOVERSION 0
)
target_compile_definitions(%s PRIVATE BORINGSSL_IMPLEMENTATION _XOPEN_SOURCE=700)
if(BUILD_SHARED_LIBS)
  target_compile_definitions(%s PUBLIC BORINGSSL_SHARED_LIBRARY)
endif()
target_include_directories(%s
  PUBLIC $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
         $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}"
)
%s

install(TARGETS %s
  EXPORT BoringSSL_%sTargets
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)

%s

install(EXPORT BoringSSL_%sTargets
  NAMESPACE BoringSSL::
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/BoringSSL_%s"
)

file(WRITE "${CMAKE_BINARY_DIR}/BoringSSL_%sConfig.cmake" [==[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_BSSL_%s_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_BSSL_%s_LOADED TRUE)
  include(CMakeFindDependencyMacro)
  if(NOT TARGET Threads::Threads)
    find_dependency(Threads)
  endif()
%s
  include("${CMAKE_CURRENT_LIST_DIR}/BoringSSL_%sTargets.cmake")
%s
endif()
]==])
install(FILES "${CMAKE_BINARY_DIR}/BoringSSL_%sConfig.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/BoringSSL_%s"
)

write_basic_package_version_file(
  "${CMAKE_BINARY_DIR}/BoringSSL_%sConfigVersion.cmake"
  VERSION ${PROJECT_VERSION}
  COMPATIBILITY AnyNewerVersion
)
install(FILES "${CMAKE_BINARY_DIR}/BoringSSL_%sConfigVersion.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/BoringSSL_%s"
)

set(_pc_extra_cf "%s")
if(BUILD_SHARED_LIBS)
  set(_pc_extra_cf "${_pc_extra_cf} -DBORINGSSL_SHARED_LIBRARY")
endif()
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/boringssl_%s.pc" CONTENT
"prefix=\${pcfiledir}/../..\nexec_prefix=\${prefix}\nlibdir=\${prefix}/lib\nincludedir=\${prefix}/include\n\nName: boringssl_%s\nDescription: %s\nURL: %s\nVersion: ${PROJECT_VERSION}\n%sLibs: -L\${libdir} -l%s%s\nCflags: ${_pc_extra_cf}\n")
install(FILES "${CMAKE_BINARY_DIR}/boringssl_%s.pc"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/pkgconfig"
)
]=],
                mod, ver,
                table.concat(rpathEntries, ";"), table.concat(appleRpathEntries, ";"),
                table.concat(depFindLines, "\n"),
                extraOptsCM,
                libName, srcExpr,
                mod, libName,
                libName, libName,
                libName,
                libName,
                libName,
                linkCM,
                libName, mod,
                hdrInstallCM,
                mod, mod,
                mod, mod, mod, table.concat(cfgDepLines, "\n"), mod, aliasCM,
                mod, mod,
                mod,
                mod, mod,
                pcCflagsBase,
                mod, mod, ctx.description or ("BoringSSL " .. mod), ctx.homepage or "", pcReqLine, libName, pcLibsExtra,
                mod
            )
            fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
        end,
        cmake = {
            generator = "Ninja",
            defines = {},
        },
        exports = function(ctx)
            local on = ctx.features and ctx.features.enabled or {}
            local lf = { "-lpthread" }
            if mod ~= "crypto" and not on["shared"] then
                lf[#lf + 1] = "-l" .. cxx_rt_lib(ctx)
            end
            return {
                includes = (mod == "crypto" or mod == "pki") and { "@PREFIX@/include" } or {},
                libdirs = { "@LIBDIR@" },
                libs = { libName },
                link_flags = lf,
                defines = on["shared"] and { "BORINGSSL_SHARED_LIBRARY" } or {},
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
            return install_via_channel(ctx, mod, libName, osCh)
        end
        if on["vcpkg"] then
            return install_via_channel(ctx, mod, libName, "vcpkg")
        end
        if on["cc"] then
            return build_via_cc(ctx, opts)
        end
        return cmakeBuild(ctx)
    end
    return portDef
end

-- Zero-rebuild umbrella port: installs relocatable `BoringSSLConfig.cmake`
-- and OpenSSL-compatible `OpenSSLConfig.cmake`.
-- All static metadata comes from `ports/boringssl--google/features.yaml`.
function M.umbrella_port()
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
        fs = ctx.fs
            local ver = assert(ctx.version, ctx.name .. ": missing version in features.yaml")
            local deps = collect_bssl_deps(ctx.all_dependencies)
            local order = { crypto = 1, ssl = 2, pki = 3, decrepit = 4 }
            table.sort(deps, function(a, b)
                return (order[a.mod] or 99) < (order[b.mod] or 99)
            end)

            local findLines = {}
            for _, d in ipairs(deps) do
                findLines[#findLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_BSSL_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    d.mod, d.pkg, d.key, d.pkg, cmake_escape(d.cfg_dir)
                )
            end

            local cfgText = string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_BSSL_UMBRELLA_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_BSSL_UMBRELLA_LOADED TRUE)
  include(CMakeFindDependencyMacro)
%s
endif()
set(BoringSSL_VERSION "%s")
set(BoringSSL_FOUND TRUE)
set(OPENSSL_FOUND TRUE)
]], table.concat(findLines, "\n"), ver)

            local verText = string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], ver)

            local bDir = util.join(ctx.prefix, "lib", "cmake", "BoringSSL")
            fs.mkdirs(bDir)
            fs.write(util.join(bDir, "BoringSSLConfig.cmake"), cfgText)
            fs.write(util.join(bDir, "BoringSSLConfigVersion.cmake"), verText)

            local oDir = util.join(ctx.prefix, "lib", "cmake", "OpenSSL")
            fs.mkdirs(oDir)
            fs.write(util.join(oDir, "OpenSSLConfig.cmake"), cfgText)
            fs.write(util.join(oDir, "OpenSSLConfigVersion.cmake"), verText)

            return { includes = {}, libdirs = {}, libs = {}, binaries = {} }
        end,
        exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
    }
end

function M.resolve_inputs(ctx)
    if ctx.has and ctx.has("plugins/recipe") then
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end
end

return M
