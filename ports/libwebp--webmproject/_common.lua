-- Shared atomic port factory for libwebp (1.3.x .. 1.99.x).
--
-- Supported upstream version range: 1.3.0 .. 1.99.99 (default 1.5.0).
-- Design principles:
--   1. True atomic compilation:
--      - `libwebp--webmproject/sharpyuv` compiles ONLY `sharpyuv/*.c` and owns
--        `include/webp/sharpyuv/{sharpyuv.h,sharpyuv_csp.h}`.
--      - `libwebp--webmproject/core` compiles ONLY `src/{dec,dsp,enc,utils}/*.c`
--        against imported `WebP::sharpyuv` and owns canonical
--        `include/webp/{decode.h,encode.h,types.h,mux_types.h}`.
--      - `libwebp--webmproject/demux` compiles ONLY `src/demux/*.c` (2 files)
--        against imported `WebP::webp` and owns `include/webp/demux.h`.
--      - `libwebp--webmproject/mux` compiles ONLY `src/mux/*.c` (4 files)
--        against imported `WebP::webp` and owns `include/webp/mux.h`.
--      - Zero full-repo rebuilds, zero `post_install` `rm` hacks.
--   2. Upstream fidelity: dynamically parses `PACKAGE_VERSION` from
--      `configure.ac`, source lists & libtool `-version-info c:r:a` SOVERSIONs
--      from each module's `Makefile.am`, runtime-dispatched per-file SIMD flags
--      (`-msse2`/`-msse4.1` on x86_64, NEON on aarch64), `WebP::*` CMake targets,
--      `GLOBAL PROPERTY` guards, `.pc` files, and `$ORIGIN` RPATHs.
--   3. Pure C ABI (`abi_surface = "c"`).
--   4. Multi-build-mode & multi-channel: `[cmake]` (default), `[cc]`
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
    apt = "libwebp-dev",
    dnf = "libwebp-devel",
    brew = "webp",
    pacman = "libwebp",
    apk = "libwebp-dev",
    zypper = "libwebp-devel",
    vcpkg = "libwebp",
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

-- Parse libtool `-version-info c:r:a` from a Makefile.am into (VERSION, SOVERSION).
local function parse_lt_version(makefilePath, nameInMake, fallbackVer, fallbackSo)
    local txt = fs.read(makefilePath) or ""
    local c, r, a = txt:match(nameInMake .. "_la_LDFLAGS[^\n]*%-version%-info%s+(%d+):(%d+):(%d+)")
    if not c then return fallbackVer, fallbackSo end
    c, r, a = tonumber(c), tonumber(r), tonumber(a)
    local maj = c - a
    return string.format("%d.%d.%d", maj, a, r), tostring(maj)
end

-- Parse `*_SOURCES` entries from a Makefile.am matching optional prefix filter.
local function parse_makefile_am_c(folder, relPrefix, matchPat)
    local txt = fs.read(util.join(folder, "Makefile.am")) or ""
    local out = {}
    local seen = {}
    for line in (txt .. "\n"):gmatch("(.-)\n") do
        local lhs, rhs = line:match("^%s*([%w_]+_SOURCES)%s*%+?=%s*(.*)$")
        if lhs and (not matchPat or lhs:match(matchPat)) then
            for tok in rhs:gmatch("[%w_%-%.]+") do
                if tok:match("%.c$") and not seen[tok] then
                    seen[tok] = true
                    out[#out + 1] = relPrefix .. "/" .. tok
                end
            end
        end
    end
    return out
end

-- Read upstream version from configure.ac and validate range.
local function read_upstream_version(ctx)
    local cfgAc = fs.read(util.join(ctx.src, "configure.ac")) or ""
    local ver = cfgAc:match("AC_INIT%s*%([^,]+,%s*%[([%d%.]+)%]")
        or assert(ctx.version, ctx.name .. ": missing version in features.yaml")
    check_ver_range(ctx, ver)
    return ver
end

-- Determine per-file SIMD flag (or nil if file should be excluded for this arch/option).
-- Returns: keep (bool), extraFlag (string or nil)
local function simd_rule_for_file(relPath, arch, enableSimd)
    local isSse2 = relPath:match("_sse2%.c$") ~= nil
    local isSse41 = relPath:match("_sse41%.c$") ~= nil
    local isNeon = relPath:match("_neon%.c$") ~= nil
    local isMips = relPath:match("_mips32%.c$") ~= nil
        or relPath:match("_mips_dsp_r2%.c$") ~= nil
        or relPath:match("_msa%.c$") ~= nil
    if not (isSse2 or isSse41 or isNeon or isMips) then
        return true, nil
    end
    if not enableSimd then
        return false, nil
    end
    local a = tostring(arch or "x86_64"):lower()
    if a == "x86_64" or a == "amd64" or a == "i686" or a == "x86" then
        if isSse2 then return true, "-msse2" end
        if isSse41 then return true, "-msse4.1" end
        return false, nil
    elseif a == "aarch64" or a == "arm64" then
        if isNeon then return true, nil end
        return false, nil
    end
    return false, nil
end

-- Render upstream `cmake/config.h.in` cleanly from triplet facts + options.
local function write_webp_config_h(ctx, ver, outPath, opts)
    local tf = _lazy_profile(ctx)
    local hdr = tf.headers or {}
    local a = tostring(ctx.arch or "x86_64"):lower()
    local isX86 = (a == "x86_64" or a == "amd64" or a == "i686" or a == "x86")
    local isArm64 = (a == "aarch64" or a == "arm64")
    local enableSimd = opts.enable_simd ~= false
    local useThread = opts.use_thread ~= false
    local nearLossless = opts.near_lossless ~= false

    local vars = {
        HAVE_BUILTIN_BSWAP16 = true,
        HAVE_BUILTIN_BSWAP32 = true,
        HAVE_BUILTIN_BSWAP64 = true,
        HAVE_UNISTD_H = (tonumber(hdr["unistd.h"]) == 1 or tostring(hdr["unistd.h"]) == "1"),
        LT_OBJDIR = ".libs/",
        PACKAGE = "WebP",
        PROJECT_NAME = "WebP",
        PACKAGE_BUGREPORT = "https://issues.webmproject.org",
        PACKAGE_NAME = "WebP",
        PACKAGE_STRING = "WebP " .. ver,
        PACKAGE_TARNAME = "WebP",
        PACKAGE_URL = (ctx.doc and ctx.doc.homepage) or "https://developers.google.com/speed/webp",
        PACKAGE_VERSION = ver,
        VERSION = ver,
        WEBP_HAVE_SSE2 = enableSimd and isX86,
        WEBP_HAVE_SSE41 = enableSimd and isX86,
        WEBP_HAVE_NEON = enableSimd and isArm64,
        WEBP_NEAR_LOSSLESS = nearLossless,
        WEBP_USE_THREAD = useThread,
    }

    local tmpl = assert(fs.read(util.join(ctx.src, "cmake", "config.h.in")), "missing cmake/config.h.in")
    local out = {}
    for line in (tmpl .. "\n"):gmatch("(.-)\n") do
        local cmVar, cmRest = line:match("^%s*#cmakedefine%s+([%w_]+)%s*(.*)$")
        if cmVar then
            local v = vars[cmVar]
            if v and v ~= false and v ~= 0 and v ~= "" then
                local rest = (cmRest or ""):gsub("@([%w_]+)@", function(k) return tostring(vars[k] or "") end)
                if rest ~= "" then
                    out[#out + 1] = "#define " .. cmVar .. " " .. rest
                else
                    out[#out + 1] = "#define " .. cmVar .. " 1"
                end
            else
                out[#out + 1] = "/* #undef " .. cmVar .. " */"
            end
        else
            out[#out + 1] = line:gsub("@([%w_]+)@", function(k) return tostring(vars[k] or "") end)
        end
    end
    fs.mkdirs(util.dirname(outPath))
    fs.write(outPath, table.concat(out, "\n"))
end

-- Collect installed atomic libwebp dependencies.
local function collect_webp_deps(depList)
    local out = {}
    local seen = {}
    for _, dep in ipairs(depList or {}) do
        local mod = tostring(dep.name or ""):match("^libwebp%-%-webmproject/([%w_%-]+)$")
        if mod and not seen[mod] and dep.prefix then
            seen[mod] = true
            local pkg = "WebP_" .. mod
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
            link_flags = m.link_flags or { "-lm" },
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
        system_effects = res.system_effects or { tostring(chName) .. ":" .. tostring(res.package or "libwebp") },
        includes = res.includes or (((mod == "sharpyuv" or mod == "core") and pfx) and { util.join(pfx, "include") } or {}),
        libdirs = res.libdirs or (pfx and { util.join(pfx, "lib") } or {}),
        libs = { libName },
        link_flags = { "-lm" },
        binaries = {},
    }
end

local function resolve_build_opts(ctx)
    local defs = (ctx.options and ctx.options.defines) or {}
    local function bool_def(k, default)
        if defs[k] == nil then return default end
        local v = tostring(defs[k]):upper()
        return not (v == "OFF" or v == "FALSE" or v == "0")
    end
    return {
        enable_simd = bool_def("WEBP_ENABLE_SIMD", true),
        use_thread = bool_def("WEBP_USE_THREAD", true),
        near_lossless = bool_def("WEBP_NEAR_LOSSLESS", true),
    }
end

-- Gather raw source list for a given atomic module dynamically from Makefile.am.
local function collect_module_sources(ctx, mod)
    local src = ctx.src
    if mod == "sharpyuv" then
        return parse_makefile_am_c(util.join(src, "sharpyuv"), "sharpyuv", nil)
    elseif mod == "core" then
        local files = {}
        local seen = {}
        local function add_all(list)
            for _, f in ipairs(list) do
                if not seen[f] then
                    seen[f] = true
                    files[#files + 1] = f
                end
            end
        end
        add_all(parse_makefile_am_c(util.join(src, "src", "dec"), "src/dec", nil))
        add_all(parse_makefile_am_c(util.join(src, "src", "dsp"), "src/dsp", nil))
        add_all(parse_makefile_am_c(util.join(src, "src", "enc"), "src/enc", nil))
        add_all(parse_makefile_am_c(util.join(src, "src", "utils"), "src/utils", nil))
        return files
    elseif mod == "demux" then
        return parse_makefile_am_c(util.join(src, "src", "demux"), "src/demux", nil)
    elseif mod == "mux" then
        return parse_makefile_am_c(util.join(src, "src", "mux"), "src/mux", nil)
    end
    error("unknown libwebp module: " .. tostring(mod))
end

local function module_lt_version(ctx, mod)
    if mod == "sharpyuv" then
        return parse_lt_version(util.join(ctx.src, "sharpyuv", "Makefile.am"), "sharpyuv", "0.1.1", "0")
    elseif mod == "core" then
        return parse_lt_version(util.join(ctx.src, "src", "Makefile.am"), "webp", "7.1.10", "7")
    elseif mod == "demux" then
        return parse_lt_version(util.join(ctx.src, "src", "demux", "Makefile.am"), "webpdemux", "2.0.16", "2")
    elseif mod == "mux" then
        return parse_lt_version(util.join(ctx.src, "src", "mux", "Makefile.am"), "webpmux", "3.1.1", "3")
    end
    return "1.0.0", "1"
end

-- Zero-CMake direct Clang+LLD build mode (`[cc]` feature).
local function build_via_cc(ctx, opts)
    local mod = opts.mod
    local libName = opts.lib_name
    local cmakeTarget = opts.cmake_target
    local portName = ctx.name
    local ver = read_upstream_version(ctx)
    local soVersion, soSover = module_lt_version(ctx, mod)
    local bopts = resolve_build_opts(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    local isShared = on["shared"] == true

    local directDeps = collect_webp_deps(ctx.dependencies)
    local allDeps = collect_webp_deps(ctx.all_dependencies)

    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    local cmakeDir = util.join(libDir, "cmake", "WebP_" .. mod)
    local cfgDir = util.join(ctx.build_dir, "cfg")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)
    fs.mkdirs(cmakeDir)
    write_webp_config_h(ctx, ver, util.join(cfgDir, "src", "webp", "config.h"), bopts)

    local rawSrcs = collect_module_sources(ctx, mod)
    local groups = { base = {}, sse2 = {}, sse41 = {} }
    for _, rel in ipairs(rawSrcs) do
        local keep, sflag = simd_rule_for_file(rel, ctx.arch, bopts.enable_simd)
        if keep then
            local full = util.join(ctx.src, rel)
            if fs.isfile(full) then
                if sflag == "-msse2" then groups.sse2[#groups.sse2 + 1] = full
                elseif sflag == "-msse4.1" then groups.sse41[#groups.sse41 + 1] = full
                else groups.base[#groups.base + 1] = full
                end
            end
        end
    end

    local incDirs = { cfgDir, ctx.src, util.join(ctx.src, "src") }
    local linkDirs = {}
    local linkLibs = {}
    local ifaceLinks = {}
    local pcReqs = {}
    local pcLibsPriv = {}
    local pcCflags = ""

    if mod == "sharpyuv" then
        fs.mkdirs(util.join(incDir, "webp", "sharpyuv"))
        for _, h in ipairs({ "sharpyuv.h", "sharpyuv_csp.h" }) do
            fs.write(util.join(incDir, "webp", "sharpyuv", h),
                assert(fs.read(util.join(ctx.src, "sharpyuv", h))))
        end
        linkLibs[#linkLibs + 1] = "m"
        ifaceLinks[#ifaceLinks + 1] = "m"
        pcLibsPriv[#pcLibsPriv + 1] = "-lm"
        pcCflags = "-I${includedir} -I${includedir}/webp"
    elseif mod == "core" then
        local sy = atomic.find_dep(ctx, "libwebp--webmproject/sharpyuv")
        assert(sy and sy.prefix, "gcpkg: libwebp--webmproject/core[cc]: missing sharpyuv")
        incDirs[#incDirs + 1] = util.join(sy.prefix, "include")
        incDirs[#incDirs + 1] = util.join(sy.prefix, "include", "webp")
        linkDirs[#linkDirs + 1] = util.join(sy.prefix, "lib")
        linkLibs[#linkLibs + 1] = "sharpyuv"
        linkLibs[#linkLibs + 1] = "m"
        ifaceLinks[#ifaceLinks + 1] = "WebP::sharpyuv"
        ifaceLinks[#ifaceLinks + 1] = "m"
        if bopts.use_thread then
            linkLibs[#linkLibs + 1] = "pthread"
            ifaceLinks[#ifaceLinks + 1] = "Threads::Threads"
            pcLibsPriv[#pcLibsPriv + 1] = "-lpthread"
        end
        pcReqs[#pcReqs + 1] = "libsharpyuv"
        pcLibsPriv[#pcLibsPriv + 1] = "-lm"
        pcCflags = "-I${includedir}"
        fs.mkdirs(util.join(incDir, "webp"))
        for _, h in ipairs({ "decode.h", "encode.h", "types.h", "mux_types.h", "demux.h", "mux.h" }) do
            fs.write(util.join(incDir, "webp", h),
                assert(fs.read(util.join(ctx.src, "src", "webp", h))))
        end
    else
        local coreDep = atomic.find_dep(ctx, "libwebp--webmproject/core")
        assert(coreDep and coreDep.prefix, "gcpkg: " .. portName .. "[cc]: missing core")
        incDirs[#incDirs + 1] = util.join(coreDep.prefix, "include")
        linkDirs[#linkDirs + 1] = util.join(coreDep.prefix, "lib")
        linkLibs[#linkLibs + 1] = "webp"
        ifaceLinks[#ifaceLinks + 1] = "WebP::webp"
        pcReqs[#pcReqs + 1] = "libwebp"
        if mod == "mux" then
            linkLibs[#linkLibs + 1] = "m"
            ifaceLinks[#ifaceLinks + 1] = "m"
            pcLibsPriv[#pcLibsPriv + 1] = "-lm"
        end
        pcCflags = ""
    end

    local baseFlags = { "-O2", "-fPIC", "-fvisibility=hidden", "-DHAVE_CONFIG_H", "-Wall" }
    if bopts.use_thread then baseFlags[#baseFlags + 1] = "-pthread" end

    local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
    local arBin = (_lazy_tc(ctx).bintool("ar")) or "ar"
    local objs = {}

    local function compile_group(tag, fileList, extraFlag)
        if #fileList == 0 then return end
        local fl = {}
        for _, x in ipairs(baseFlags) do fl[#fl + 1] = x end
        if extraFlag then fl[#fl + 1] = extraFlag end
        local odir = util.join(ctx.build_dir, "cc_" .. mod .. "_" .. tag)
        fs.mkdirs(odir)
        local compiled = _lazy_cc(ctx).compile {
            sources = fileList,
            includes = incDirs,
            flags = fl,
            cxx = false,
            outdir = odir,
            cwd = ctx.src,
            compiler = ccBin,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = portName .. ":" .. tag,
        }
        for _, o in ipairs(compiled) do objs[#objs + 1] = o end
    end

    compile_group("base", groups.base, nil)
    compile_group("sse2", groups.sse2, "-msse2")
    compile_group("sse41", groups.sse41, "-msse4.1")

    local outFile, soname
    if isShared then
        outFile = "lib" .. libName .. ".so." .. soVersion
        soname = "lib" .. libName .. ".so." .. soSover
        local rpathArgs = { "-Wl,-rpath,$ORIGIN" }
        for _, d in ipairs(allDeps) do
            rpathArgs[#rpathArgs + 1] = "-Wl,-rpath,$ORIGIN/../../" .. d.key .. "/lib"
        end
        local lcmd = util.concat({ ccBin, "-shared" }, _lazy_tc(ctx).linker_flags(), { "-Wl,-soname," .. soname, "-o", util.join(libDir, outFile) })
        for _, rp in ipairs(rpathArgs) do lcmd[#lcmd + 1] = rp end
        for _, o in ipairs(objs) do lcmd[#lcmd + 1] = o end
        for _, ld in ipairs(linkDirs) do lcmd[#lcmd + 1] = "-L" .. ld end
        for _, l in ipairs(linkLibs) do lcmd[#lcmd + 1] = "-l" .. l end
        ctx.exec(lcmd, { cwd = ctx.src, log = ctx.log })
        fs.symlink(outFile, util.join(libDir, soname))
        fs.symlink(soname, util.join(libDir, "lib" .. libName .. ".so"))
    else
        outFile = "lib" .. libName .. ".a"
        local arCmd = { arBin, "rcs", util.join(libDir, outFile) }
        for _, o in ipairs(objs) do arCmd[#arCmd + 1] = o end
        ctx.exec(arCmd, { cwd = ctx.src, log = ctx.log })
    end

    local ccPcLibs = { libName }
    if mod == "sharpyuv" or mod == "mux" then
        ccPcLibs[#ccPcLibs + 1] = "m"
    elseif mod == "core" then
        ccPcLibs[#ccPcLibs + 1] = "m"
        if bopts.use_thread then ccPcLibs[#ccPcLibs + 1] = "pthread" end
    end
    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "lib" .. libName,
        description = (ctx.description or ("libwebp " .. mod)) .. " (gcpkg cc build)",
        version = ver,
        requires = pcReqs,
        libs = ccPcLibs,
        libs_private = {},
        cflags = pcCflags,
    })

    local kind = isShared and "SHARED" or "STATIC"
    local soProp = soname and ('    IMPORTED_SONAME "' .. soname .. '"\n') or ""
    local linkProp = (#ifaceLinks > 0) and ('    INTERFACE_LINK_LIBRARIES "' .. table.concat(ifaceLinks, ";") .. '"\n') or ""
    local incProp = (mod == "sharpyuv")
        and '"${_IMPORT_PREFIX}/include;${_IMPORT_PREFIX}/include/webp"'
        or '"${_IMPORT_PREFIX}/include"'
    local extraAlias = (mod == "mux") and [[
if(NOT TARGET WebP::webpmux)
  add_library(WebP::webpmux INTERFACE IMPORTED)
  set_target_properties(WebP::webpmux PROPERTIES INTERFACE_LINK_LIBRARIES "WebP::libwebpmux")
endif()
]] or ""

    fs.write(util.join(cmakeDir, "WebP_" .. mod .. "Targets.cmake"),
        'get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n\n' ..
        string.format([[
if(NOT TARGET WebP::%s)
  add_library(WebP::%s %s IMPORTED)
  set_target_properties(WebP::%s PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
%s    INTERFACE_INCLUDE_DIRECTORIES %s
%s  )
endif()
%s]], cmakeTarget, cmakeTarget, kind, cmakeTarget, outFile, soProp, incProp, linkProp, extraAlias))

    local cfgLines = {}
    for _, d in ipairs(directDeps) do
        cfgLines[#cfgLines + 1] = string.format(
            '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_WEBP_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
            d.mod, d.pkg, d.key, d.pkg, cmake_escape(d.cfg_dir)
        )
    end
    fs.write(util.join(cmakeDir, "WebP_" .. mod .. "Config.cmake"),
        "get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_WEBP_" .. mod .. "_LOADED)\n" ..
        "if(NOT _gcpkg_loaded)\n" ..
        "  set_property(GLOBAL PROPERTY _GCPKG_WEBP_" .. mod .. "_LOADED TRUE)\n" ..
        "  include(CMakeFindDependencyMacro)\n" ..
        "  if(NOT TARGET Threads::Threads)\n    find_dependency(Threads)\n  endif()\n" ..
        table.concat(cfgLines, "\n") .. "\n" ..
        '  include("${CMAKE_CURRENT_LIST_DIR}/WebP_' .. mod .. 'Targets.cmake")\n' ..
        "endif()\n")
    fs.write(util.join(cmakeDir, "WebP_" .. mod .. "ConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], ver))

    return {
        includes = (mod == "sharpyuv") and { incDir, util.join(incDir, "webp") } or (mod == "core" and { incDir } or {}),
        libdirs = { libDir },
        libs = { libName },
        link_flags = (mod == "core" and bopts.use_thread) and { "-lm", "-lpthread" } or { "-lm" },
        binaries = {},
    }
end

-- Atomic libwebp subport factory (`sharpyuv`, `core`, `demux`, `mux`).
-- All static metadata comes from each subport's sibling `features.yaml`.
function M.module_port(opts)
    local mod = assert(opts.mod, "libwebp module_port requires mod")
    local libName = assert(opts.lib_name, "libwebp module_port requires lib_name")
    local cmakeTarget = assert(opts.cmake_target, "libwebp module_port requires cmake_target")

    local portDef = recipe.cmake {
        pre_build = function(ctx)
        fs = ctx.fs
            local ver = read_upstream_version(ctx)
            local soVersion, soSover = module_lt_version(ctx, mod)
            local bopts = resolve_build_opts(ctx)
            local directDeps = collect_webp_deps(ctx.dependencies)
            local allDeps = collect_webp_deps(ctx.all_dependencies)

            local cfgDir = util.join(ctx.build_dir, "cfg")
            write_webp_config_h(ctx, ver, util.join(cfgDir, "src", "webp", "config.h"), bopts)

            local rawSrcs = collect_module_sources(ctx, mod)
            local srcsCM = {}
            local simdPropCM = {}
            for _, rel in ipairs(rawSrcs) do
                local keep, sflag = simd_rule_for_file(rel, ctx.arch, bopts.enable_simd)
                if keep and fs.isfile(util.join(ctx.src, rel)) then
                    srcsCM[#srcsCM + 1] = '  "' .. rel .. '"'
                    if sflag then
                        simdPropCM[#simdPropCM + 1] = string.format(
                            'set_source_files_properties("%s" PROPERTIES COMPILE_OPTIONS "%s")',
                            rel, sflag
                        )
                    end
                end
            end

            local depFindLines = {}
            local cfgDepLines = {}
            for _, d in ipairs(directDeps) do
                local dirEsc = cmake_escape(d.cfg_dir)
                depFindLines[#depFindLines + 1] = string.format(
                    'get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_WEBP_%s_LOADED)\nif(NOT _dep_loaded)\n  find_package(%s CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\nendif()',
                    d.mod, d.pkg, dirEsc
                )
                cfgDepLines[#cfgDepLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_WEBP_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    d.mod, d.pkg, d.key, d.pkg, dirEsc
                )
            end

            local rpathEntries = { "$ORIGIN" }
            local appleRpathEntries = { "@loader_path" }
            for _, d in ipairs(allDeps) do
                rpathEntries[#rpathEntries + 1] = "$ORIGIN/../../" .. d.key .. "/lib"
                appleRpathEntries[#appleRpathEntries + 1] = "@loader_path/../../" .. d.key .. "/lib"
            end

            local pubIncCM = ""
            local targetLinkCM = ""
            local hdrInstallCM = ""
            local pcReqLine = ""
            local pcPrivLine = ""
            local pcCflagsLine = "Cflags: -I\\${includedir}"
            local extraAliasCM = ""

            if mod == "sharpyuv" then
                pubIncCM = [[
  PUBLIC $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>
         $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
         $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}/webp>]]
                targetLinkCM = "if(UNIX)\n  target_link_libraries(sharpyuv PUBLIC m)\nendif()"
                hdrInstallCM = [[
install(FILES
  "${CMAKE_CURRENT_SOURCE_DIR}/sharpyuv/sharpyuv.h"
  "${CMAKE_CURRENT_SOURCE_DIR}/sharpyuv/sharpyuv_csp.h"
  DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/webp/sharpyuv"
)]]
                pcPrivLine = ""
                pcCflagsLine = "Cflags: -I\\${includedir} -I\\${includedir}/webp"
            elseif mod == "core" then
                pubIncCM = [[
  PUBLIC $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src>
         $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>]]
                targetLinkCM = [[
target_link_libraries(webp PUBLIC WebP::sharpyuv)
if(UNIX)
  target_link_libraries(webp PUBLIC m)
endif()
if(WEBP_USE_THREAD)
  find_package(Threads REQUIRED)
  target_link_libraries(webp PUBLIC Threads::Threads)
endif()]]
                hdrInstallCM = [[
install(FILES
  "${CMAKE_CURRENT_SOURCE_DIR}/src/webp/decode.h"
  "${CMAKE_CURRENT_SOURCE_DIR}/src/webp/encode.h"
  "${CMAKE_CURRENT_SOURCE_DIR}/src/webp/types.h"
  "${CMAKE_CURRENT_SOURCE_DIR}/src/webp/mux_types.h"
  "${CMAKE_CURRENT_SOURCE_DIR}/src/webp/demux.h"
  "${CMAKE_CURRENT_SOURCE_DIR}/src/webp/mux.h"
  DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/webp"
)]]
                pcReqLine = "Requires: libsharpyuv\n"
                pcPrivLine = ""
            elseif mod == "demux" then
                pubIncCM = "  PUBLIC $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
                targetLinkCM = "target_link_libraries(webpdemux PUBLIC WebP::webp)"
                hdrInstallCM = 'install(DIRECTORY DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")'
                pcReqLine = "Requires: libwebp\n"
                pcCflagsLine = ""
            elseif mod == "mux" then
                pubIncCM = "  PUBLIC $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
                targetLinkCM = [[
target_link_libraries(libwebpmux PUBLIC WebP::webp)
if(UNIX)
  target_link_libraries(libwebpmux PUBLIC m)
endif()]]
                hdrInstallCM = 'install(DIRECTORY DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")'
                pcReqLine = "Requires: libwebp\n"
                pcPrivLine = ""
                pcCflagsLine = ""
                extraAliasCM = [[
  if(NOT TARGET WebP::webpmux)
    add_library(WebP::webpmux INTERFACE IMPORTED)
    set_target_properties(WebP::webpmux PROPERTIES INTERFACE_LINK_LIBRARIES "WebP::libwebpmux")
  endif()]]
            end

            local pcExtraLibs = ""
            if mod == "sharpyuv" or mod == "mux" then
                pcExtraLibs = " -lm"
            elseif mod == "core" then
                pcExtraLibs = bopts.use_thread and " -lm -lpthread" or " -lm"
            end
            local cm = string.format([=[
cmake_minimum_required(VERSION 3.16)
project(WebP_%s LANGUAGES C VERSION %s)

include(CMakePackageConfigHelpers)
include(GNUInstallDirs)

set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if(NOT WIN32)
  set(CMAKE_C_VISIBILITY_PRESET hidden)
endif()

set(CMAKE_INSTALL_RPATH "%s")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "%s")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

option(WEBP_ENABLE_SIMD "Enable SIMD optimizations" ON)
option(WEBP_USE_THREAD "Enable threading support" ON)
option(WEBP_NEAR_LOSSLESS "Enable near-lossless encoding" ON)

%s

add_library(%s
%s
)
add_library(WebP::%s ALIAS %s)
set_target_properties(%s PROPERTIES
  OUTPUT_NAME "%s"
  VERSION "%s"
  SOVERSION "%s"
)
target_compile_definitions(%s PRIVATE HAVE_CONFIG_H)
target_include_directories(%s
%s
  PRIVATE "%s"
          "${CMAKE_CURRENT_SOURCE_DIR}"
          "${CMAKE_CURRENT_SOURCE_DIR}/src"
)
%s
%s

install(TARGETS %s
  EXPORT WebP_%sTargets
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)

%s

install(EXPORT WebP_%sTargets
  NAMESPACE WebP::
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/WebP_%s"
)

file(WRITE "${CMAKE_BINARY_DIR}/WebP_%sConfig.cmake" [==[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_WEBP_%s_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_WEBP_%s_LOADED TRUE)
  include(CMakeFindDependencyMacro)
  if(NOT TARGET Threads::Threads)
    find_dependency(Threads)
  endif()
%s
  include("${CMAKE_CURRENT_LIST_DIR}/WebP_%sTargets.cmake")
%s
endif()
]==])
install(FILES "${CMAKE_BINARY_DIR}/WebP_%sConfig.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/WebP_%s"
)

write_basic_package_version_file(
  "${CMAKE_BINARY_DIR}/WebP_%sConfigVersion.cmake"
  VERSION ${PROJECT_VERSION}
  COMPATIBILITY AnyNewerVersion
)
install(FILES "${CMAKE_BINARY_DIR}/WebP_%sConfigVersion.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/WebP_%s"
)

file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/lib%s.pc" CONTENT
"prefix=\${pcfiledir}/../..\nexec_prefix=\${prefix}\nlibdir=\${prefix}/lib\nincludedir=\${prefix}/include\n\nName: lib%s\nDescription: %s\nURL: %s\nVersion: ${PROJECT_VERSION}\n%sLibs: -L\${libdir} -l%s%s\n%s%s\n")
install(FILES "${CMAKE_BINARY_DIR}/lib%s.pc"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/pkgconfig"
)
]=],
                mod, ver,
                table.concat(rpathEntries, ";"), table.concat(appleRpathEntries, ";"),
                table.concat(depFindLines, "\n"),
                cmakeTarget, table.concat(srcsCM, "\n"),
                cmakeTarget, cmakeTarget,
                cmakeTarget, libName, soVersion, soSover,
                cmakeTarget,
                cmakeTarget, pubIncCM, cmake_escape(cfgDir),
                table.concat(simdPropCM, "\n"),
                targetLinkCM,
                cmakeTarget, mod,
                hdrInstallCM,
                mod, mod,
                mod, mod, mod, table.concat(cfgDepLines, "\n"), mod, extraAliasCM,
                mod, mod,
                mod,
                mod, mod,
                libName, libName, ctx.description or ("libwebp " .. mod), ctx.homepage or "", pcReqLine, libName, pcExtraLibs, pcPrivLine, pcCflagsLine,
                libName
            )
            fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
        end,
        cmake = {
            generator = "Ninja",
            defines = {
                WEBP_ENABLE_SIMD = "ON",
                WEBP_USE_THREAD = "ON",
                WEBP_NEAR_LOSSLESS = "ON",
            },
        },
        exports = {
            includes = (mod == "sharpyuv") and { "@PREFIX@/include", "@PREFIX@/include/webp" } or (mod == "core" and { "@PREFIX@/include" } or {}),
            libdirs = { "@LIBDIR@" },
            libs = { libName },
            link_flags = (mod == "core") and { "-lm", "-lpthread" } or { "-lm" },
            binaries = {},
        },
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

-- Zero-rebuild umbrella port: installs relocatable `WebPConfig.cmake` in both
-- `share/WebP/cmake/` (upstream location) and `lib/cmake/WebP/`.
-- All static metadata comes from `ports/libwebp--webmproject/features.yaml`.
function M.umbrella_port()
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
        fs = ctx.fs
            local ver = assert(ctx.version, ctx.name .. ": missing version in features.yaml")
            local deps = collect_webp_deps(ctx.all_dependencies)
            local order = { sharpyuv = 1, core = 2, demux = 3, mux = 4 }
            table.sort(deps, function(a, b)
                return (order[a.mod] or 99) < (order[b.mod] or 99)
            end)

            local targetMap = {
                sharpyuv = "WebP::sharpyuv",
                core = "WebP::webp",
                demux = "WebP::webpdemux",
                mux = "WebP::libwebpmux",
            }
            local findLines = {}
            local webpLibs = {}
            local coreKey = nil
            for _, d in ipairs(deps) do
                if d.mod == "core" then coreKey = d.key end
                if targetMap[d.mod] then webpLibs[#webpLibs + 1] = targetMap[d.mod] end
                findLines[#findLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_WEBP_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    d.mod, d.pkg, d.key, d.pkg, cmake_escape(d.cfg_dir)
                )
            end

            local incLine = coreKey and string.format(
                'get_filename_component(WebP_INCLUDE_DIR "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/include" ABSOLUTE)\nset(WebP_INCLUDE_DIRS "${WebP_INCLUDE_DIR}")\nset(WEBP_INCLUDE_DIRS "${WebP_INCLUDE_DIR}")',
                coreKey
            ) or ""

            local cfgText = string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_WEBP_UMBRELLA_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_WEBP_UMBRELLA_LOADED TRUE)
  include(CMakeFindDependencyMacro)
%s
endif()
set(WebP_VERSION "%s")
set(WEBP_VERSION "%s")
set(WebP_FOUND TRUE)
%s
set(WebP_LIBRARIES "%s")
set(WEBP_LIBRARIES "${WebP_LIBRARIES}")
]], table.concat(findLines, "\n"), ver, ver, incLine, table.concat(webpLibs, ";"))

            local verText = string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], ver)

            for _, relDir in ipairs({
                util.join("lib", "cmake", "WebP"),
                util.join("share", "WebP", "cmake"),
            }) do
                local dir = util.join(ctx.prefix, relDir)
                fs.mkdirs(dir)
                fs.write(util.join(dir, "WebPConfig.cmake"), cfgText)
                fs.write(util.join(dir, "WebPConfigVersion.cmake"), verText)
            end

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
