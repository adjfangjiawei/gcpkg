-- Shared atomic port factory for Google Protocol Buffers (C++).
--
-- Supported upstream version range: 27.0 .. 39.99 (default 29.3).
-- Design principles:
--   1. Zero third-party vendoring: depends on independent top-level ports
--      `utf8-range--protocolbuffers`, `abseil`, and (optionally in `full`)
--      `zlib--madler`. Never rebuilds vendored third-party libraries.
--   2. True atomic compilation directly from upstream `src/file_lists.cmake`:
--      - `protobuf--protocolbuffers/lite`: compiles ONLY `libprotobuf_lite_srcs`
--        (25 files) -> `libprotobuf-lite` + canonical lite headers.
--      - `protobuf--protocolbuffers/full`: compiles ONLY `libprotobuf_srcs`
--        (76 files) -> `libprotobuf` + full headers + well-known `.proto` files.
--      - `protobuf--protocolbuffers/protoc`: compiles ONLY `libprotoc_srcs`
--        + `protoc` CLI against imported `protobuf::libprotobuf` (zero
--        recompilation of `libprotobuf`, zero header overlap).
--      - Zero full-repo rebuilds, zero `post_install` `rm` hacks, zero test/probe stalls.
--   3. Upstream fidelity: dynamic version parsing from `CMakeLists.txt`,
--      ELF linker version scripts (`lib*.map`), hidden symbol visibility,
--      `PROTOBUF_USE_DLLS`/`LIBPROTOBUF_EXPORTS`/`LIBPROTOC_EXPORTS`,
--      `protobuf::*` CMake targets + `protobuf-generate.cmake`, `.pc` files,
--      and purely `$ORIGIN`-based relocatable RPATHs.
--   4. Multi-build-mode & multi-channel: `[cmake]` (default), `[cc]`
--      (parallel multi-core Clang+LLD), `[static]`/`[shared]`, and pluggable
--      install channels (`[system]`, `[apt]`, `[dnf]`, `[brew]`, `[pacman]`, `[vcpkg]`).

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
    apt = "libprotobuf-dev protobuf-compiler",
    dnf = "protobuf-devel protobuf-compiler",
    brew = "protobuf",
    pacman = "protobuf",
    vcpkg = "protobuf",
}

M.ABSL_TARGETS = {
    "absl_check", "absl_log", "algorithm", "base", "bind_front", "bits",
    "btree", "cleanup", "cord", "core_headers", "debugging", "die_if_null",
    "dynamic_annotations", "flags", "flat_hash_map", "flat_hash_set",
    "function_ref", "hash", "if_constexpr", "layout", "log_initialize",
    "log_globals", "log_severity", "memory", "node_hash_map", "node_hash_set",
    "optional", "random_distributions", "random_random", "span", "status",
    "statusor", "strings", "synchronization", "time", "type_traits",
    "utility", "variant",
}

local function cmake_escape(p)
    return tostring(p):gsub("\\", "/")
end

-- Extract upstream `protobuf_VERSION_STRING` (e.g. "5.29.3") -> package ver "29.3.0".
-- Version range is read strictly from `features.yaml` (`ctx.version_range`).
local function detect_protobuf_version(ctx)
    local ver = ctx.version
    local lo, hi = tostring(ctx.version_range or ""):match("^([^%.]+%.[^%.]+)%.%.(.+)$")
    if lo and hi then
        _lazy_atomic(ctx).check_version_range(ctx.name, ver, lo, hi)
    end
    local cmPath = util.join(ctx.src, "CMakeLists.txt")
    local txt = fs.isfile(cmPath) and fs.read(cmPath) or ""
    local fullVer = txt:match('set%(protobuf_VERSION_STRING%s+"([^"]+)"%)')
    if fullVer then
        local _, min, pat = fullVer:match("^(%d+)%.(%d+)%.(%d+)")
        if min and pat then
            return min .. "." .. pat .. ".0", fullVer
        end
    end
    local soVer = tostring(ver):match("^%d+%.%d+%.%d+$") and tostring(ver) or (tostring(ver) .. ".0")
    return soVer, "5." .. tostring(ver)
end

-- Parse a `set(VAR ...)` list from `src/file_lists.cmake`.
local function parse_file_list(text, varName, srcRoot)
    local block = text:match("set%s*%(%s*" .. varName .. "%s+(.-)%)")
    if not block then return {} end
    local out = {}
    for line in block:gmatch("[^\r\n]+") do
        line = line:gsub("#.*$", "")
        for tok in line:gmatch("%S+") do
            tok = tok:gsub('^"(.*)"$', "%1")
            tok = tok:gsub("%${protobuf_SOURCE_DIR}/?", "")
            if tok ~= "" then
                out[#out + 1] = srcRoot and util.join(srcRoot, tok) or tok
            end
        end
    end
    return out
end

local function find_dep_by_name(ctx, name)
    local d = atomic.find_dep(ctx, name)
    if d and d.prefix then return d end
    for _, dep in ipairs(ctx.all_dependencies or {}) do
        if dep.name == name and dep.prefix then return dep end
    end
    return nil
end

local function collect_protobuf_deps(depList)
    local out = {}
    local seen = {}
    for _, dep in ipairs(depList or {}) do
        local mod = tostring(dep.name or ""):match("^protobuf%-%-protocolbuffers/([%w_%-]+)$")
        if mod and not seen[mod] and dep.prefix then
            seen[mod] = true
            local pkg = "Protobuf_" .. mod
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

local function absl_pc_requires()
    local out = {}
    for _, t in ipairs(M.ABSL_TARGETS) do
        out[#out + 1] = "absl_" .. t
    end
    return out
end

local function absl_cmake_targets()
    local out = {}
    for _, t in ipairs(M.ABSL_TARGETS) do
        out[#out + 1] = "absl::" .. t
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
            binaries = (mod == "protoc") and { "protoc" } or {},
        }
    end
    local res = channels.install_pkg(chName, M.CHANNEL_PACKAGES, {
        store = ctx.store, roots = ctx.ports, ctx = ctx,
        exec = ctx.exec, log = ctx.log, env = ctx.env,
    })
    local pfx = res.prefix
    return {
        scope = "system",
        system_effects = res.system_effects or { tostring(chName) .. ":" .. tostring(res.package or "protobuf") },
        includes = res.includes or (pfx and { util.join(pfx, "include") } or {}),
        libdirs = res.libdirs or (pfx and { util.join(pfx, "lib") } or {}),
        libs = { libName },
        link_flags = { "-lpthread" },
        binaries = (mod == "protoc") and { "protoc" } or {},
    }
end

-- Install headers listed in `file_lists.cmake` preserving relative paths under `src/` (or repo root for `upb*`).
local function install_header_list(srcRoot, dstIncDir, relPaths)
    for _, rel in ipairs(relPaths) do
        local srcFile = util.join(srcRoot, rel)
        if fs.isfile(srcFile) then
            local sub = rel:gsub("^src/", "")
            local dstFile = util.join(dstIncDir, sub)
            fs.mkdirs(util.dirname(dstFile))
            fs.write(dstFile, assert(fs.read(srcFile), "failed reading " .. srcFile))
        end
    end
end

-- Zero-CMake direct parallel Clang+LLD build mode (`[cc]` feature).
local function build_via_cc(ctx, opts)
    local portName = ctx.name
    local mod = opts.mod
    local libName = opts.lib_name
    local targetName = opts.cmake_target
    local soVer = detect_protobuf_version(ctx)

    local on = ctx.features and ctx.features.enabled or {}
    local isShared = on["shared"] == true
    local defs = (ctx.options and ctx.options.defines) or {}
    local noRttiVal = tostring(defs.protobuf_DISABLE_RTTI or ""):upper()
    local disableRtti = (noRttiVal == "ON" or noRttiVal == "TRUE" or noRttiVal == "1")

    local flText = assert(fs.read(util.join(ctx.src, "src", "file_lists.cmake")),
        "gcpkg: " .. portName .. "[cc]: missing src/file_lists.cmake")

    local abslDep = assert(find_dep_by_name(ctx, "abseil"), portName .. "[cc]: missing abseil")
    local utf8Dep = find_dep_by_name(ctx, "utf8-range--protocolbuffers")
    local zlibDep = (mod == "full" and on["zlib"]) and find_dep_by_name(ctx, "zlib--madler") or nil
    local fullDep = (mod == "protoc") and assert(find_dep_by_name(ctx, "protobuf--protocolbuffers/full"),
        "gcpkg: protoc[cc]: missing protobuf--protocolbuffers/full") or nil

    local depFlags = atomic.collect_dep_flags(ctx)

    local libDir = util.join(ctx.prefix, "lib")
    local binDir = util.join(ctx.prefix, "bin")
    local incDir = util.join(ctx.prefix, "include")
    local cmakeDir = util.join(libDir, "cmake", "Protobuf_" .. mod)
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)
    fs.mkdirs(cmakeDir)
    if mod == "protoc" then fs.mkdirs(binDir) end

    local srcVar, hdrVar, mapFile, expDef
    if mod == "lite" then
        srcVar, hdrVar, mapFile, expDef = "libprotobuf_lite_srcs", "libprotobuf_lite_hdrs", "src/libprotobuf-lite.map", "LIBPROTOBUF_EXPORTS"
    elseif mod == "full" then
        srcVar, hdrVar, mapFile, expDef = "libprotobuf_srcs", "libprotobuf_hdrs", "src/libprotobuf.map", "LIBPROTOBUF_EXPORTS"
    elseif mod == "protoc" then
        srcVar, hdrVar, mapFile, expDef = "libprotoc_srcs", "libprotoc_hdrs", "src/libprotoc.map", "LIBPROTOC_EXPORTS"
    end

    local srcs = parse_file_list(flText, srcVar, ctx.src)
    local hdrs = parse_file_list(flText, hdrVar, nil)
    install_header_list(ctx.src, incDir, hdrs)
    if mod == "full" then
        local wkts = parse_file_list(flText, "wkt_protos_files", nil)
        install_header_list(ctx.src, incDir, wkts)
    end
    if mod == "protoc" then
        local genSrc = util.join(ctx.src, "cmake", "protobuf-generate.cmake")
        if fs.isfile(genSrc) then
            fs.write(util.join(cmakeDir, "protobuf-generate.cmake"), fs.read(genSrc))
        end
    end

    local incDirs = { util.join(ctx.src, "src"), ctx.src }
    for _, i in ipairs(depFlags.includes) do incDirs[#incDirs + 1] = i end

    local cflags = {
        "-O2", "-fPIC", "-std=c++17",
        "-fvisibility=hidden", "-fvisibility-inlines-hidden",
        "-DGOOGLE_PROTOBUF_CMAKE_BUILD",
    }
    if disableRtti then
        cflags[#cflags + 1] = "-fno-rtti"
        cflags[#cflags + 1] = "-DGOOGLE_PROTOBUF_NO_RTTI=1"
    end
    if zlibDep then cflags[#cflags + 1] = "-DHAVE_ZLIB" end
    if isShared then
        cflags[#cflags + 1] = "-DPROTOBUF_USE_DLLS"
        cflags[#cflags + 1] = "-D" .. expDef
    elseif mod == "protoc" then
        cflags[#cflags + 1] = "-DLIBPROTOC_EXPORTS"
    end

    local cxxBin = (ctx.compiler and ctx.compiler.cxx) or (ctx.env and ctx.env.CXX) or "clang++"
    local arBin = (_lazy_tc(ctx).bintool("ar")) or "ar"

    local objs = _lazy_cc(ctx).compile {
        sources = srcs,
        includes = incDirs,
        flags = cflags,
        cxx = true,
        outdir = util.join(ctx.build_dir, "cc_" .. mod),
        cwd = ctx.src,
        compiler = cxxBin,
        jobs = ctx.jobs,
        exec = ctx.exec,
        record = ctx.record,
        log = ctx.log,
        tag = portName,
    }

    local rpathArgs = { "-Wl,-rpath,$ORIGIN" }
    local binRpathArgs = { "-Wl,-rpath,$ORIGIN/../lib" }
    local seenKey = {}
    for _, d in ipairs(ctx.all_dependencies or {}) do
        if d.prefix and fs.isdir(util.join(d.prefix, "lib")) then
            local k = util.basename(d.prefix)
            if not seenKey[k] then
                seenKey[k] = true
                rpathArgs[#rpathArgs + 1] = "-Wl,-rpath,$ORIGIN/../../" .. k .. "/lib"
                binRpathArgs[#binRpathArgs + 1] = "-Wl,-rpath,$ORIGIN/../../" .. k .. "/lib"
            end
        end
    end

    local outFile, soname
    if isShared then
        outFile = "lib" .. libName .. ".so." .. soVer
        soname = outFile
        local lcmd = util.concat({ cxxBin, "-shared" }, _lazy_tc(ctx).linker_flags(), { "-Wl,-soname," .. soname, "-o", util.join(libDir, outFile) })
        local mapPath = util.join(ctx.src, mapFile)
        if ctx.os == "linux" and fs.isfile(mapPath) then
            lcmd[#lcmd + 1] = "-Wl,--version-script=" .. mapPath
        end
        for _, rp in ipairs(rpathArgs) do lcmd[#lcmd + 1] = rp end
        for _, o in ipairs(objs) do lcmd[#lcmd + 1] = o end
        for _, ld in ipairs(depFlags.libdirs) do lcmd[#lcmd + 1] = "-L" .. ld end
        for _, l in ipairs(depFlags.libs) do lcmd[#lcmd + 1] = "-l" .. l end
        for _, lf in ipairs(depFlags.link_flags) do lcmd[#lcmd + 1] = lf end
        lcmd[#lcmd + 1] = "-lpthread"
        ctx.exec(lcmd, { cwd = ctx.src, log = ctx.log })
        fs.symlink(outFile, util.join(libDir, "lib" .. libName .. ".so"))
    else
        outFile = "lib" .. libName .. ".a"
        local arCmd = { arBin, "rcs", util.join(libDir, outFile) }
        for _, o in ipairs(objs) do arCmd[#arCmd + 1] = o end
        ctx.exec(arCmd, { cwd = ctx.src, log = ctx.log })
    end

    if mod == "protoc" then
        local mainObj = _lazy_cc(ctx).compile {
            sources = { util.join(ctx.src, "src", "google", "protobuf", "compiler", "main.cc") },
            includes = incDirs,
            flags = cflags,
            cxx = true,
            outdir = util.join(ctx.build_dir, "cc_protoc_bin"),
            cwd = ctx.src,
            compiler = cxxBin,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = portName .. ":bin",
        }
        local bcmd = util.concat({ cxxBin }, _lazy_tc(ctx).linker_flags(), { "-o", util.join(binDir, "protoc") })
        for _, rp in ipairs(binRpathArgs) do bcmd[#bcmd + 1] = rp end
        bcmd[#bcmd + 1] = mainObj[1]
        bcmd[#bcmd + 1] = "-L" .. libDir
        bcmd[#bcmd + 1] = "-lprotoc"
        for _, ld in ipairs(depFlags.libdirs) do bcmd[#bcmd + 1] = "-L" .. ld end
        for _, l in ipairs(depFlags.libs) do bcmd[#bcmd + 1] = "-l" .. l end
        for _, lf in ipairs(depFlags.link_flags) do bcmd[#bcmd + 1] = lf end
        bcmd[#bcmd + 1] = "-lpthread"
        ctx.exec(bcmd, { cwd = ctx.src, log = ctx.log })
    end

    local pcReqs = {}
    if mod == "lite" or mod == "full" then
        pcReqs[#pcReqs + 1] = "utf8_range"
        for _, r in ipairs(absl_pc_requires()) do pcReqs[#pcReqs + 1] = r end
        if zlibDep then pcReqs[#pcReqs + 1] = "zlib" end
    elseif mod == "protoc" then
        pcReqs[#pcReqs + 1] = "protobuf"
    end
    local pcCflags = "-I${includedir}" .. (isShared and " -DPROTOBUF_USE_DLLS" or "")
    local pcName = (mod == "lite") and "protobuf-lite" or ((mod == "full") and "protobuf" or "protoc")
    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = pcName,
        description = (ctx.description or pcName) .. " (gcpkg cc build)",
        version = soVer,
        requires = pcReqs,
        libs = { libName, "pthread" },
        cflags = pcCflags,
    })

    local kind = isShared and "SHARED" or "STATIC"
    local soProp = soname and ('    IMPORTED_SONAME "' .. soname .. '"\n') or ""
    local defProp = isShared and '    INTERFACE_COMPILE_DEFINITIONS "PROTOBUF_USE_DLLS"\n' or ""
    local ifaceLinks = absl_cmake_targets()
    if mod == "lite" or mod == "full" then
        ifaceLinks[#ifaceLinks + 1] = "utf8_range::utf8_validity"
        if zlibDep then ifaceLinks[#ifaceLinks + 1] = "ZLIB::ZLIB" end
    elseif mod == "protoc" then
        ifaceLinks[#ifaceLinks + 1] = "protobuf::libprotobuf"
    end
    ifaceLinks[#ifaceLinks + 1] = "Threads::Threads"

    local protocExeCM = ""
    if mod == "protoc" then
        protocExeCM = [[
if(NOT TARGET protobuf::protoc)
  add_executable(protobuf::protoc IMPORTED)
  set_target_properties(protobuf::protoc PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/bin/protoc"
  )
endif()
]]
    end

    fs.write(util.join(cmakeDir, "Protobuf_" .. mod .. "Targets.cmake"),
        'get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n\n' ..
        string.format([[
if(NOT TARGET protobuf::%s)
  add_library(protobuf::%s %s IMPORTED)
  set_target_properties(protobuf::%s PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
%s%s    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
    INTERFACE_COMPILE_FEATURES "cxx_std_17"
    INTERFACE_LINK_LIBRARIES "%s"
  )
endif()
%s]], targetName, targetName, kind, targetName, outFile, soProp, defProp, table.concat(ifaceLinks, ";"), protocExeCM))

    local cfgFindLines = {}
    local abslKey = util.basename(abslDep.prefix)
    local abslCfg = cmake_escape(util.join(abslDep.prefix, "lib", "cmake", "absl"))
    cfgFindLines[#cfgFindLines + 1] = string.format(
        '  get_property(_absl_loaded GLOBAL PROPERTY _GCPKG_ABSL_UMBRELLA_LOADED)\n  if(NOT _absl_loaded)\n    find_package(absl CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/absl" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
        abslKey, abslCfg
    )
    if utf8Dep and (mod == "lite" or mod == "full") then
        local uk = util.basename(utf8Dep.prefix)
        local ucfg = cmake_escape(util.join(utf8Dep.prefix, "lib", "cmake", "utf8_range"))
        cfgFindLines[#cfgFindLines + 1] = string.format(
            '  get_property(_u8_loaded GLOBAL PROPERTY _GCPKG_UTF8_RANGE_LOADED)\n  if(NOT _u8_loaded)\n    find_package(utf8_range CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/utf8_range" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
            uk, ucfg
        )
    end
    if zlibDep then
        local zk = util.basename(zlibDep.prefix)
        local zcfg = cmake_escape(util.join(zlibDep.prefix, "lib", "cmake", "ZLIB"))
        cfgFindLines[#cfgFindLines + 1] = string.format(
            '  get_property(_zlib_loaded GLOBAL PROPERTY _GCPKG_ZLIB_LOADED)\n  if(NOT _zlib_loaded)\n    find_package(ZLIB CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/ZLIB" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
            zk, zcfg
        )
    end
    if fullDep then
        local fk = util.basename(fullDep.prefix)
        local fcfg = cmake_escape(util.join(fullDep.prefix, "lib", "cmake", "Protobuf_full"))
        cfgFindLines[#cfgFindLines + 1] = string.format(
            '  get_property(_pf_loaded GLOBAL PROPERTY _GCPKG_PROTOBUF_full_LOADED)\n  if(NOT _pf_loaded)\n    find_package(Protobuf_full CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/Protobuf_full" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
            fk, fcfg
        )
    end
    local genInc = (mod == "protoc") and '  if(EXISTS "${CMAKE_CURRENT_LIST_DIR}/protobuf-generate.cmake")\n    include("${CMAKE_CURRENT_LIST_DIR}/protobuf-generate.cmake")\n  endif()\n' or ""

    fs.write(util.join(cmakeDir, "Protobuf_" .. mod .. "Config.cmake"),
        "get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_PROTOBUF_" .. mod .. "_LOADED)\n" ..
        "if(NOT _gcpkg_loaded)\n" ..
        "  set_property(GLOBAL PROPERTY _GCPKG_PROTOBUF_" .. mod .. "_LOADED TRUE)\n" ..
        "  include(CMakeFindDependencyMacro)\n" ..
        "  if(NOT TARGET Threads::Threads)\n    find_dependency(Threads)\n  endif()\n" ..
        table.concat(cfgFindLines, "\n") .. "\n" ..
        '  include("${CMAKE_CURRENT_LIST_DIR}/Protobuf_' .. mod .. 'Targets.cmake")\n' ..
        genInc ..
        "endif()\n")

    fs.write(util.join(cmakeDir, "Protobuf_" .. mod .. "ConfigVersion.cmake"), string.format([[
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
        libs = { libName },
        link_flags = { "-lpthread" },
        defines = isShared and { "PROTOBUF_USE_DLLS" } or {},
        binaries = (mod == "protoc") and { "protoc" } or {},
    }
end

-- Atomic Protobuf subport factory (`lite`, `full`, `protoc`).
-- All static metadata (port, version, version_range, license, homepage,
-- description, abi_surface, stdlib_support, source, dependencies) comes
-- exclusively from sibling `features.yaml`.
function M.module_port(opts)
    local mod = assert(opts.mod, "protobuf module_port requires mod")
    local libName = assert(opts.lib_name, "protobuf module_port requires lib_name")
    local targetName = assert(opts.cmake_target, "protobuf module_port requires cmake_target")

    local portDef = recipe.cmake {
        pre_build = function(ctx)
        fs = ctx.fs
            local portName = ctx.name
            local soVer = detect_protobuf_version(ctx)
            local on = ctx.features and ctx.features.enabled or {}
            local abslDep = assert(find_dep_by_name(ctx, "abseil"), portName .. ": missing abseil")
            local utf8Dep = find_dep_by_name(ctx, "utf8-range--protocolbuffers")
            local zlibDep = (mod == "full" and on["zlib"]) and find_dep_by_name(ctx, "zlib--madler") or nil
            local fullDep = (mod == "protoc") and assert(find_dep_by_name(ctx, "protobuf--protocolbuffers/full"),
                portName .. ": missing protobuf--protocolbuffers/full") or nil

            local rpathEntries = { "$ORIGIN" }
            local appleRpathEntries = { "@loader_path" }
            local binRpathEntries = { "$ORIGIN/../lib" }
            local appleBinRpathEntries = { "@executable_path/../lib" }
            local seenKey = {}
            for _, d in ipairs(ctx.all_dependencies or {}) do
                if d.prefix and fs.isdir(util.join(d.prefix, "lib")) then
                    local k = util.basename(d.prefix)
                    if not seenKey[k] then
                        seenKey[k] = true
                        rpathEntries[#rpathEntries + 1] = "$ORIGIN/../../" .. k .. "/lib"
                        appleRpathEntries[#appleRpathEntries + 1] = "@loader_path/../../" .. k .. "/lib"
                        binRpathEntries[#binRpathEntries + 1] = "$ORIGIN/../../" .. k .. "/lib"
                        appleBinRpathEntries[#appleBinRpathEntries + 1] = "@executable_path/../../" .. k .. "/lib"
                    end
                end
            end

            local abslKey = util.basename(abslDep.prefix)
            local abslCfg = cmake_escape(util.join(abslDep.prefix, "lib", "cmake", "absl"))

            local findDepsCM = {
                string.format('find_package(absl CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)', abslCfg),
            }
            local cfgFindDepsCM = {
                string.format('  get_property(_absl_loaded GLOBAL PROPERTY _GCPKG_ABSL_UMBRELLA_LOADED)\n  if(NOT _absl_loaded)\n    find_package(absl CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/absl" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()', abslKey, abslCfg),
            }

            if utf8Dep and (mod == "lite" or mod == "full") then
                local uk = util.basename(utf8Dep.prefix)
                local ucfg = cmake_escape(util.join(utf8Dep.prefix, "lib", "cmake", "utf8_range"))
                findDepsCM[#findDepsCM + 1] = string.format(
                    'find_package(utf8_range CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)', ucfg
                )
                cfgFindDepsCM[#cfgFindDepsCM + 1] = string.format(
                    '  get_property(_u8_loaded GLOBAL PROPERTY _GCPKG_UTF8_RANGE_LOADED)\n  if(NOT _u8_loaded)\n    find_package(utf8_range CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/utf8_range" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()', uk, ucfg
                )
            end

            local zlibCM = "set(HAVE_ZLIB 0)\nset(ZLIB_LIBRARIES \"\")"
            if zlibDep then
                local zk = util.basename(zlibDep.prefix)
                local zcfg = cmake_escape(util.join(zlibDep.prefix, "lib", "cmake", "ZLIB"))
                findDepsCM[#findDepsCM + 1] = string.format(
                    'find_package(ZLIB CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)', zcfg
                )
                zlibCM = "set(HAVE_ZLIB 1)\nset(ZLIB_LIBRARIES ZLIB::ZLIB)"
                cfgFindDepsCM[#cfgFindDepsCM + 1] = string.format(
                    '  get_property(_zlib_loaded GLOBAL PROPERTY _GCPKG_ZLIB_LOADED)\n  if(NOT _zlib_loaded)\n    find_package(ZLIB CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/ZLIB" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    zk, zcfg
                )
            end

            if fullDep then
                local fk = util.basename(fullDep.prefix)
                local fcfg = cmake_escape(util.join(fullDep.prefix, "lib", "cmake", "Protobuf_full"))
                findDepsCM[#findDepsCM + 1] = string.format(
                    'find_package(Protobuf_full CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)', fcfg
                )
                cfgFindDepsCM[#cfgFindDepsCM + 1] = string.format(
                    '  get_property(_pf_loaded GLOBAL PROPERTY _GCPKG_PROTOBUF_full_LOADED)\n  if(NOT _pf_loaded)\n    find_package(Protobuf_full CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/Protobuf_full" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()', fk, fcfg
                )
            end

            local bodyCM = ""
            local installTargetsList = targetName
            local extraInstallCM = ""
            local genCfgIncludeCM = ""
            local pcName, pcReqsStr, pcConflictLine

            local abslListCM = table.concat(absl_cmake_targets(), "\n  ")

            if mod == "lite" then
                pcName = "protobuf-lite"
                pcReqsStr = "utf8_range " .. table.concat(absl_pc_requires(), " ")
                pcConflictLine = ""
                bodyCM = string.format([[
add_library(libprotobuf-lite ${libprotobuf_lite_srcs})
add_library(protobuf::libprotobuf-lite ALIAS libprotobuf-lite)
if(UNIX AND NOT APPLE AND EXISTS "${protobuf_SOURCE_DIR}/src/libprotobuf-lite.map")
  target_link_options(libprotobuf-lite PRIVATE -Wl,--version-script=${protobuf_SOURCE_DIR}/src/libprotobuf-lite.map)
endif()
target_include_directories(libprotobuf-lite PUBLIC
  $<BUILD_INTERFACE:${protobuf_SOURCE_DIR}/src>
  $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)
target_link_libraries(libprotobuf-lite
  PUBLIC
    ${protobuf_ABSL_USED_TARGETS}
    Threads::Threads
  PRIVATE
    utf8_range::utf8_validity
)
protobuf_configure_target(libprotobuf-lite)
target_compile_features(libprotobuf-lite PUBLIC cxx_std_17)
if(BUILD_SHARED_LIBS)
  target_compile_definitions(libprotobuf-lite PUBLIC PROTOBUF_USE_DLLS PRIVATE LIBPROTOBUF_EXPORTS)
endif()
set_target_properties(libprotobuf-lite PROPERTIES
  VERSION ${protobuf_VERSION}
  OUTPUT_NAME "protobuf-lite"
  C_VISIBILITY_PRESET hidden
  CXX_VISIBILITY_PRESET hidden
  VISIBILITY_INLINES_HIDDEN ON
)
foreach(_hdr IN LISTS libprotobuf_lite_hdrs)
  file(RELATIVE_PATH _rel "${protobuf_SOURCE_DIR}/src" "${_hdr}")
  get_filename_component(_dir "${_rel}" DIRECTORY)
  install(FILES "${_hdr}" DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/${_dir}")
endforeach()
]])
            elseif mod == "full" then
                pcName = "protobuf"
                pcReqsStr = "utf8_range " .. table.concat(absl_pc_requires(), " ") .. (zlibDep and " zlib" or "")
                pcConflictLine = "Conflicts: protobuf-lite\n"
                bodyCM = [[
add_library(libprotobuf ${libprotobuf_srcs})
add_library(protobuf::libprotobuf ALIAS libprotobuf)
if(UNIX AND NOT APPLE AND EXISTS "${protobuf_SOURCE_DIR}/src/libprotobuf.map")
  target_link_options(libprotobuf PRIVATE -Wl,--version-script=${protobuf_SOURCE_DIR}/src/libprotobuf.map)
endif()
target_include_directories(libprotobuf PUBLIC
  $<BUILD_INTERFACE:${protobuf_SOURCE_DIR}/src>
  $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)
target_link_libraries(libprotobuf
  PUBLIC
    ${protobuf_ABSL_USED_TARGETS}
    Threads::Threads
  PRIVATE
    utf8_range::utf8_validity
    ${ZLIB_LIBRARIES}
)
protobuf_configure_target(libprotobuf)
target_compile_features(libprotobuf PUBLIC cxx_std_17)
if(BUILD_SHARED_LIBS)
  target_compile_definitions(libprotobuf PUBLIC PROTOBUF_USE_DLLS PRIVATE LIBPROTOBUF_EXPORTS)
endif()
set_target_properties(libprotobuf PROPERTIES
  VERSION ${protobuf_VERSION}
  OUTPUT_NAME "protobuf"
  C_VISIBILITY_PRESET hidden
  CXX_VISIBILITY_PRESET hidden
  VISIBILITY_INLINES_HIDDEN ON
)
foreach(_hdr IN LISTS libprotobuf_hdrs wkt_protos_files)
  file(RELATIVE_PATH _rel "${protobuf_SOURCE_DIR}/src" "${_hdr}")
  get_filename_component(_dir "${_rel}" DIRECTORY)
  install(FILES "${_hdr}" DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/${_dir}")
endforeach()
]]
            elseif mod == "protoc" then
                pcName = "protoc"
                pcReqsStr = "protobuf"
                pcConflictLine = ""
                installTargetsList = "libprotoc protoc"
                extraInstallCM = [[
if(EXISTS "${protobuf_SOURCE_DIR}/cmake/protobuf-generate.cmake")
  install(FILES "${protobuf_SOURCE_DIR}/cmake/protobuf-generate.cmake"
    DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/Protobuf_protoc"
  )
endif()
]]
                genCfgIncludeCM = '  if(EXISTS "${CMAKE_CURRENT_LIST_DIR}/protobuf-generate.cmake")\n    include("${CMAKE_CURRENT_LIST_DIR}/protobuf-generate.cmake")\n  endif()'
                bodyCM = string.format([[
add_library(libprotoc ${libprotoc_srcs})
add_library(protobuf::libprotoc ALIAS libprotoc)
if(UNIX AND NOT APPLE AND EXISTS "${protobuf_SOURCE_DIR}/src/libprotoc.map")
  target_link_options(libprotoc PRIVATE -Wl,--version-script=${protobuf_SOURCE_DIR}/src/libprotoc.map)
endif()
target_include_directories(libprotoc
  PUBLIC
    $<BUILD_INTERFACE:${protobuf_SOURCE_DIR}/src>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  PRIVATE
    "${protobuf_SOURCE_DIR}"
)
target_link_libraries(libprotoc
  PUBLIC
    protobuf::libprotobuf
    ${protobuf_ABSL_USED_TARGETS}
    Threads::Threads
)
protobuf_configure_target(libprotoc)
target_compile_features(libprotoc PUBLIC cxx_std_17)
if(BUILD_SHARED_LIBS)
  target_compile_definitions(libprotoc PUBLIC PROTOBUF_USE_DLLS PRIVATE LIBPROTOC_EXPORTS)
else()
  target_compile_definitions(libprotoc PRIVATE LIBPROTOC_EXPORTS)
endif()
set_target_properties(libprotoc PROPERTIES
  VERSION ${protobuf_VERSION}
  OUTPUT_NAME "protoc"
  C_VISIBILITY_PRESET hidden
  CXX_VISIBILITY_PRESET hidden
  VISIBILITY_INLINES_HIDDEN ON
)

add_executable(protoc "${protobuf_SOURCE_DIR}/src/google/protobuf/compiler/main.cc")
add_executable(protobuf::protoc ALIAS protoc)
target_link_libraries(protoc PRIVATE libprotoc protobuf::libprotobuf ${protobuf_ABSL_USED_TARGETS} Threads::Threads)
set_target_properties(protoc PROPERTIES
  INSTALL_RPATH "%s"
)
if(APPLE)
  set_target_properties(protoc PROPERTIES INSTALL_RPATH "%s")
endif()

foreach(_hdr IN LISTS libprotoc_hdrs)
  if(_hdr MATCHES "^${protobuf_SOURCE_DIR}/src/")
    file(RELATIVE_PATH _rel "${protobuf_SOURCE_DIR}/src" "${_hdr}")
  else()
    file(RELATIVE_PATH _rel "${protobuf_SOURCE_DIR}" "${_hdr}")
  endif()
  get_filename_component(_dir "${_rel}" DIRECTORY)
  install(FILES "${_hdr}" DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/${_dir}")
endforeach()
]], table.concat(binRpathEntries, ";"), table.concat(appleBinRpathEntries, ";"))
            end

            local cm = string.format([=[
cmake_minimum_required(VERSION 3.16)
project(Protobuf_%s LANGUAGES C CXX VERSION %s)

include(CMakePackageConfigHelpers)
include(GNUInstallDirs)
find_package(Threads REQUIRED)

set(protobuf_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
set(protobuf_VERSION "%s")
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

set(CMAKE_INSTALL_RPATH "%s")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "%s")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

option(protobuf_DISABLE_RTTI "Disable RTTI in protobuf binaries" OFF)
option(protobuf_UNICODE "Define UNICODE" OFF)

%s
%s

set(protobuf_ABSL_USED_TARGETS
  %s
)

include("${protobuf_SOURCE_DIR}/src/file_lists.cmake")
include("${protobuf_SOURCE_DIR}/cmake/protobuf-configure-target.cmake")

%s

install(TARGETS %s
  EXPORT Protobuf_%sTargets
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)
%s
install(EXPORT Protobuf_%sTargets
  NAMESPACE protobuf::
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/Protobuf_%s"
)

file(WRITE "${CMAKE_BINARY_DIR}/Protobuf_%sConfig.cmake" [==[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_PROTOBUF_%s_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_PROTOBUF_%s_LOADED TRUE)
  include(CMakeFindDependencyMacro)
  if(NOT TARGET Threads::Threads)
    find_dependency(Threads)
  endif()
%s
  include("${CMAKE_CURRENT_LIST_DIR}/Protobuf_%sTargets.cmake")
%s
endif()
]==])
install(FILES "${CMAKE_BINARY_DIR}/Protobuf_%sConfig.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/Protobuf_%s"
)

write_basic_package_version_file(
  "${CMAKE_BINARY_DIR}/Protobuf_%sConfigVersion.cmake"
  VERSION ${protobuf_VERSION}
  COMPATIBILITY AnyNewerVersion
)
install(FILES "${CMAKE_BINARY_DIR}/Protobuf_%sConfigVersion.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/Protobuf_%s"
)

set(_pc_cf "-I\${includedir}")
if(BUILD_SHARED_LIBS)
  set(_pc_cf "${_pc_cf} -DPROTOBUF_USE_DLLS")
endif()
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/%s.pc" CONTENT
"prefix=\${pcfiledir}/../..\nexec_prefix=\${prefix}\nlibdir=\${prefix}/lib\nincludedir=\${prefix}/include\n\nName: %s\nDescription: %s\nVersion: ${protobuf_VERSION}\nRequires: %s\nLibs: -L\${libdir} -l%s -lpthread\nCflags: ${_pc_cf}\n%s")
install(FILES "${CMAKE_BINARY_DIR}/%s.pc"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/pkgconfig"
)
]=],
                mod, soVer,
                soVer,
                table.concat(rpathEntries, ";"), table.concat(appleRpathEntries, ";"),
                table.concat(findDepsCM, "\n"),
                zlibCM,
                abslListCM,
                bodyCM,
                installTargetsList, mod,
                extraInstallCM,
                mod, mod,
                mod, mod, mod, table.concat(cfgFindDepsCM, "\n"), mod, genCfgIncludeCM,
                mod, mod,
                mod,
                mod, mod,
                pcName, pcName, (ctx.description or pcName), pcReqsStr, libName, pcConflictLine,
                pcName
            )
            fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
        end,
        cmake = {
            generator = "Ninja",
            defines = {},
        },
        exports = function(ctx)
            local on = ctx.features and ctx.features.enabled or {}
            return {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { libName },
                link_flags = { "-lpthread" },
                defines = on["shared"] and { "PROTOBUF_USE_DLLS" } or {},
                binaries = (mod == "protoc") and { "protoc" } or {},
            }
        end,
    }

    local cmakeBuild = portDef.build
    portDef.resolve_inputs = M.resolve_inputs
    portDef.build = function(ctx)
        fs = ctx.fs
        fs = ctx.fs
        local on = ctx.features and ctx.features.enabled or {}
        local chRes = _handle_channel_mode(ctx)
            if chRes then return chRes end
        if on["cc"] then return build_via_cc(ctx, opts) end
        return cmakeBuild(ctx)
    end
    return portDef
end

-- Zero-rebuild umbrella port (all static metadata & atomic members declared in features.yaml).
function M.umbrella_port()
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
        fs = ctx.fs
            local ver = ctx.version
            local soVer = tostring(ver):match("^%d+%.%d+%.%d+$") and tostring(ver) or (tostring(ver) .. ".0")
            local deps = collect_protobuf_deps(ctx.all_dependencies)
            local order = { lite = 1, full = 2, protoc = 3 }
            table.sort(deps, function(a, b)
                return (order[a.mod] or 99) < (order[b.mod] or 99)
            end)

            local findLines = {}
            local fullKey = nil
            local protocPrefix = nil
            for _, d in ipairs(deps) do
                if d.mod == "full" then fullKey = d.key end
                if d.mod == "protoc" then protocPrefix = d.prefix end
                findLines[#findLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_PROTOBUF_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    d.mod, d.pkg, d.key, d.pkg, cmake_escape(d.cfg_dir)
                )
            end

            local incLine = fullKey and string.format(
                'get_filename_component(Protobuf_INCLUDE_DIRS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/include" ABSOLUTE)\nset(Protobuf_INCLUDE_DIR "${Protobuf_INCLUDE_DIRS}")',
                fullKey
            ) or ""

            local cfgText = string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_PROTOBUF_UMBRELLA_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_PROTOBUF_UMBRELLA_LOADED TRUE)
  include(CMakeFindDependencyMacro)
%s
endif()
set(protobuf_VERSION "%s")
set(Protobuf_VERSION "%s")
set(protobuf_FOUND TRUE)
set(Protobuf_FOUND TRUE)
%s
if(TARGET protobuf::libprotobuf)
  set(Protobuf_LIBRARIES protobuf::libprotobuf)
elseif(TARGET protobuf::libprotobuf-lite)
  set(Protobuf_LIBRARIES protobuf::libprotobuf-lite)
endif()
]], table.concat(findLines, "\n"), soVer, soVer, incLine)

            local verText = string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], soVer)

            local genTxt = nil
            if protocPrefix then
                local gp = util.join(protocPrefix, "lib", "cmake", "Protobuf_protoc", "protobuf-generate.cmake")
                if fs.isfile(gp) then genTxt = fs.read(gp) end
            end

            local lDir = util.join(ctx.prefix, "lib", "cmake", "protobuf")
            fs.mkdirs(lDir)
            fs.write(util.join(lDir, "protobuf-config.cmake"), cfgText)
            fs.write(util.join(lDir, "protobuf-config-version.cmake"), verText)
            if genTxt then fs.write(util.join(lDir, "protobuf-generate.cmake"), genTxt) end

            local uDir = util.join(ctx.prefix, "lib", "cmake", "Protobuf")
            fs.mkdirs(uDir)
            fs.write(util.join(uDir, "ProtobufConfig.cmake"), cfgText)
            fs.write(util.join(uDir, "ProtobufConfigVersion.cmake"), verText)
            if genTxt then fs.write(util.join(uDir, "protobuf-generate.cmake"), genTxt) end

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
