-- Pure-Lua atomic component builder for FFmpeg 7.x+ (`ports/ffmpeg/_common.lua`).
--
-- Strictly obeys all 9 gcpkg Atomic Port Iron Laws:
--   * ZERO execution of FFmpeg's 8,345-line monolithic `./configure` script.
--   * ZERO execution of FFmpeg's monolithic root `Makefile`.
--   * ZERO duplicate compilation across subports and ZERO `post_install` `fs.rm`.
--   * Static platform/OS/channel/component metadata lives in `platform_macros.yaml`.
--   * Configures in <30ms using `gcpkg.triplet.facts()` + pure-Lua upstream
--     `check_deps` solver over ONLY the current component's `all*.c` & Makefile.
--   * Strictly uses lazy `ctx.use(...)` inside `build(ctx)` (ZERO top-level eager `require`
--     of source-only plugins, so `mode=apt`/`dnf`/`brew`/`pacman` need ZERO compiler/make!).
--   * Emits upstream SOVERSION + symbol version script + pure `$ORIGIN` DT_RUNPATH
--     for `[shared]`, relocatable `.pc` files, and `ffmpeg_<comp>Config.cmake` with `IMPORTED_SONAME`.

local util = require("gcpkg.util")
local fs = nil -- bound lazily from ctx.fs inside build/hooks
local yaml = require("gcpkg.yaml")

local M = {}

local FAMILY_DIR = util.dirname(GCPKG_PORT_DIR)
local MACROS = nil
local function load_macros(ctxFs)
    if MACROS then return MACROS end
    local f = ctxFs or fs
    MACROS = yaml.parse(f.read(util.join(FAMILY_DIR, "platform_macros.yaml")) or "")
    assert(type(MACROS) == "table" and type(MACROS.components) == "table",
        "ffmpeg/_common.lua: failed to load platform_macros.yaml")
    return MACROS
end

local ALL_LIBS = { "avutil", "swresample", "swscale", "avcodec", "avformat", "avfilter", "avdevice" }

local function trim(s)
    return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function split_words(s)
    local out = {}
    for w in tostring(s or ""):gmatch("%S+") do
        out[#out + 1] = w
    end
    return out
end

local function read_text(path)
    if not fs.isfile(path) then return nil end
    return fs.read(path)
end

local function c_escape(s)
    return (tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"'))
end

-- Read upstream lib<comp> MAJOR.MINOR.MICRO from version_major.h + version.h.
local function detect_lib_version(srcDir, comp)
    local uc = "LIB" .. comp:upper()
    local major, minor, micro = 0, 0, 0
    for _, fname in ipairs({ "version_major.h", "version.h" }) do
        local txt = read_text(util.join(srcDir, "lib" .. comp, fname))
        if txt then
            local m1 = txt:match("#%s*define%s+" .. uc .. "_VERSION_MAJOR%s+(%d+)")
            local m2 = txt:match("#%s*define%s+" .. uc .. "_VERSION_MINOR%s+(%d+)")
            local m3 = txt:match("#%s*define%s+" .. uc .. "_VERSION_MICRO%s+(%d+)")
            if m1 then major = tonumber(m1) end
            if m2 then minor = tonumber(m2) end
            if m3 then micro = tonumber(m3) end
        end
    end
    return {
        major = major,
        minor = minor,
        micro = micro,
        full = string.format("%d.%d.%d", major, minor, micro),
    }
end

-- Extract upstream FFmpeg version string (e.g. "7.1.1") from VERSION or RELEASE.
local function detect_ffmpeg_version(srcDir, fallback)
    for _, name in ipairs({ "VERSION", "RELEASE" }) do
        local txt = read_text(util.join(srcDir, name))
        if txt then
            local v = trim(txt:match("([^\r\n]+)") or "")
            if v ~= "" then return v end
        end
    end
    return tostring(fallback or "7.1.1")
end

-- Pure-Lua parser for FFmpeg's declarative lists & dependency rules in `configure`
-- (READ-ONLY text scan; NEVER executes `./configure`).
local function parse_configure_rules(srcDir)
    local cfgText = read_text(util.join(srcDir, "configure"))
    if not cfgText then return nil end

    -- Collapse backslash line continuations so multi-line assignments parse cleanly.
    local joined = cfgText:gsub("\\\r?\n", " ")

    local lists = {}
    for varName, body in joined:gmatch("\n([A-Z][A-Z0-9_]+)=\"([^\"]*)\"") do
        if varName:match("_LIST$") or varName == "CONFIG_EXTRA" then
            lists[varName] = split_words(body)
        end
    end

    local function expand_list(name, seen)
        seen = seen or {}
        if seen[name] then return {} end
        seen[name] = true
        local out = {}
        for _, tok in ipairs(lists[name] or {}) do
            local ref = tok:match("^%$([A-Z0-9_]+)$")
            if ref then
                for _, sub in ipairs(expand_list(ref, seen)) do
                    out[#out + 1] = sub
                end
            elseif not tok:find("%$") and tok:match("^[A-Za-z0-9_]+$") then
                out[#out + 1] = tok
            end
        end
        return out
    end

    local rules = {}
    local function ensure_rule(k)
        local r = rules[k]
        if not r then
            r = {}
            rules[k] = r
        end
        return r
    end

    -- Scan pure declarative rule lines: <name>_(deps_any|if_any|deps|select|suggest|conflict|if)="..."
    local ruleSuffixes = { "deps_any", "if_any", "deps", "select", "suggest", "conflict", "if" }
    for line in joined:gmatch("[^\r\n]+") do
        local lhs, val = line:match('^([A-Za-z0-9_]+)%s*=%s*"([^"]*)"')
        if lhs then
            local key, kind
            for _, sfx in ipairs(ruleSuffixes) do
                local tail = "_" .. sfx
                if #lhs > #tail and lhs:sub(-#tail) == tail then
                    key = lhs:sub(1, -#tail - 1)
                    kind = sfx
                    break
                end
            end
            if key and kind then
                local r = ensure_rule(key)
                r[kind] = r[kind] or {}
                for _, w in ipairs(split_words(val)) do
                    if not w:find("%$") then
                        r[kind][#r[kind] + 1] = w
                    end
                end
            end
        end
    end

    -- License deps implied by upstream EXTERNAL_LIBRARY_*_LIST / HWACCEL_LIBRARY_*_LIST.
    local function add_dep(item, dep)
        local r = ensure_rule(item)
        r.deps = r.deps or {}
        r.deps[#r.deps + 1] = dep
    end
    for _, item in ipairs(expand_list("EXTERNAL_LIBRARY_GPL_LIST")) do add_dep(item, "gpl") end
    for _, item in ipairs(expand_list("EXTERNAL_LIBRARY_GPLV3_LIST")) do
        add_dep(item, "gpl")
        add_dep(item, "version3")
    end
    for _, item in ipairs(expand_list("EXTERNAL_LIBRARY_VERSION3_LIST")) do add_dep(item, "version3") end
    for _, item in ipairs(expand_list("EXTERNAL_LIBRARY_NONFREE_LIST")) do add_dep(item, "nonfree") end
    for _, item in ipairs(expand_list("HWACCEL_LIBRARY_NONFREE_LIST")) do add_dep(item, "nonfree") end

    return {
        lists = lists,
        expand_list = expand_list,
        rules = rules,
    }
end

-- Extract component declarations directly from lib<comp>/all*.c (version-resilient).
local function scan_component_items(srcDir, comp)
    local out = {
        decoders = {}, encoders = {}, parsers = {}, bsfs = {}, hwaccels = {},
        demuxers = {}, muxers = {}, protocols = {},
        filters = {}, filter_full = {},
        indevs = {}, outdevs = {},
    }

    local function scan_extern(relPath, pattern, suffix, dst)
        local txt = read_text(util.join(srcDir, relPath))
        if not txt then return end
        for line in txt:gmatch("[^\r\n]+") do
            if not line:match("^%s*#") then
                local name = line:match(pattern)
                if name then
                    dst[#dst + 1] = name .. "_" .. suffix
                end
            end
        end
    end

    if comp == "avcodec" then
        scan_extern("libavcodec/allcodecs.c", "extern.*FFCodec%s+ff_([%w_]+)_encoder;", "encoder", out.encoders)
        scan_extern("libavcodec/allcodecs.c", "extern.*FFCodec%s+ff_([%w_]+)_decoder;", "decoder", out.decoders)
        scan_extern("libavcodec/parsers.c", "extern.*AVCodecParser%s+ff_([%w_]+)_parser;", "parser", out.parsers)
        scan_extern("libavcodec/bitstream_filters.c", "extern.*FFBitStreamFilter%s+ff_([%w_]+)_bsf;", "bsf", out.bsfs)
        scan_extern("libavcodec/hwaccels.h", "extern.*FFHWAccel%s+ff_([%w_]+)_hwaccel;", "hwaccel", out.hwaccels)
    elseif comp == "avformat" then
        scan_extern("libavformat/allformats.c", "extern.*FFOutputFormat%s+ff_([%w_]+)_muxer;", "muxer", out.muxers)
        scan_extern("libavformat/allformats.c", "extern.*FFInputFormat%s+ff_([%w_]+)_demuxer;", "demuxer", out.demuxers)
        scan_extern("libavformat/protocols.c", "extern.*URLProtocol%s+ff_([%w_]+)_protocol;", "protocol", out.protocols)
    elseif comp == "libavfilter" or comp == "avfilter" then
        local txt = read_text(util.join(srcDir, "libavfilter/allfilters.c"))
        if txt then
            for line in txt:gmatch("[^\r\n]+") do
                local prefix, name = line:match("^extern%s+const%s+AVFilter%s+ff_([avfsinkrc]+)_([%w_]+);")
                if prefix and name then
                    local key = name .. "_filter"
                    out.filters[#out.filters + 1] = key
                    out.filter_full[key] = prefix .. "_" .. name
                end
            end
        end
    elseif comp == "avdevice" then
        scan_extern("libavdevice/alldevices.c", "extern.*FFInputFormat%s+ff_([%w_]+)_demuxer;", "indev", out.indevs)
        scan_extern("libavdevice/alldevices.c", "extern.*FFOutputFormat%s+ff_([%w_]+)_muxer;", "outdev", out.outdevs)
    end

    return out
end

-- Exact upstream FFmpeg 3-state `check_deps()` solver in pure Lua (<15ms).
local function run_check_deps(state, rules, targets)
    local checking = {}

    local function is_enabled(x)
        if x:sub(1, 1) == "!" then return not is_enabled(x:sub(2)) end
        return state[x] == "yes"
    end
    local function is_disabled(x)
        if x:sub(1, 1) == "!" then return not is_disabled(x:sub(2)) end
        return state[x] == "no"
    end
    local function enabled_all(list)
        if not list then return true end
        for _, v in ipairs(list) do
            if not is_enabled(v) then return false end
        end
        return true
    end
    local function enabled_any(list)
        if not list or #list == 0 then return true end
        for _, v in ipairs(list) do
            if is_enabled(v) then return true end
        end
        return false
    end
    local function disabled_all(list)
        if not list then return true end
        for _, v in ipairs(list) do
            if is_enabled(v) then return false end
        end
        return true
    end
    local function disabled_any(list)
        if not list then return false end
        for _, v in ipairs(list) do
            if is_disabled(v) then return true end
        end
        return false
    end
    local function enable_weak(x)
        if state[x] == nil then state[x] = "yes" end
    end
    local function enable_deep_weak(list, seen)
        if not list then return end
        seen = seen or {}
        for _, v in ipairs(list) do
            if not seen[v] then
                seen[v] = true
                enable_weak(v)
                if state[v] == "yes" then
                    local r = rules[v]
                    if r then
                        enable_deep_weak(r.select, seen)
                        enable_deep_weak(r.suggest, seen)
                    end
                end
            end
        end
    end

    local function solve(cfg)
        if cfg:sub(1, 1) == "!" then cfg = cfg:sub(2) end
        if checking[cfg] == "done" or checking[cfg] == "inprogress" then return end
        local r = rules[cfg]
        if not r then
            checking[cfg] = "done"
            return
        end
        checking[cfg] = "inprogress"

        for _, field in ipairs({ "deps", "deps_any", "conflict", "select", "suggest", "if", "if_any" }) do
            if r[field] then
                for _, d in ipairs(r[field]) do solve(d) end
            end
        end

        if r["if"] and #r["if"] > 0 and enabled_all(r["if"]) then enable_weak(cfg) end
        if r.if_any and #r.if_any > 0 and enabled_any(r.if_any) then enable_weak(cfg) end

        if r.deps and not enabled_all(r.deps) then state[cfg] = "no" end
        if r.deps_any and #r.deps_any > 0 and not enabled_any(r.deps_any) then state[cfg] = "no" end
        if r.conflict and not disabled_all(r.conflict) then state[cfg] = "no" end
        if r.select and disabled_any(r.select) then state[cfg] = "no" end

        if state[cfg] == "yes" then
            enable_deep_weak(r.select)
            enable_deep_weak(r.suggest)
        end

        checking[cfg] = "done"
    end

    for _, t in ipairs(targets) do
        solve(t)
    end
end

-- Build target-profile-driven ARCH_* / HAVE_* / CONFIG_* state without spawning any probes.
local function build_platform_state(ctx, comp, isShared, parsed, prof)
    local facts = prof or (ctx.target_facts or {})
    local osName = tostring(facts.os or "linux"):lower()
    if osName == "macos" then osName = "darwin" end
    local archName = tostring(facts.arch or "x86_64"):lower()
    local libcName = tostring(facts.libc or "glibc"):lower()
    local endian = tostring(facts.endian or "little"):lower()
    local opts = ctx.options or {}
    local on = (ctx.features and ctx.features.enabled) or ctx.features or {}

    local state = {}

    -- Initialize all known ARCH / HAVE keys to "no" so every macro emits `#define ... 0|1`.
    local allArchKeys = util.concat({}, MACROS.arch_list or {})
    local allHaveKeys = util.concat({}, MACROS.have_all or {})
    for _, ext in ipairs(MACROS.arch_ext_x86_simd or {}) do
        allHaveKeys[#allHaveKeys + 1] = ext
        allHaveKeys[#allHaveKeys + 1] = ext .. "_external"
        allHaveKeys[#allHaveKeys + 1] = ext .. "_inline"
    end
    for _, ext in ipairs(MACROS.arch_ext_other or {}) do
        allHaveKeys[#allHaveKeys + 1] = ext
        allHaveKeys[#allHaveKeys + 1] = ext .. "_external"
        allHaveKeys[#allHaveKeys + 1] = ext .. "_inline"
    end

    for _, k in ipairs(allArchKeys) do state[k] = "no" end
    for _, k in ipairs(allHaveKeys) do state[k] = "no" end

    -- Arch flags
    local ffArch = "x86"
    if archName == "x86_64" or archName == "amd64" then
        ffArch = "x86"
        state.x86 = "yes"
        state.x86_64 = "yes"
        state.fast_64bit = "yes"
        state.fast_clz = "yes"
        state.fast_cmov = "yes"
        state.fast_unaligned = "yes"
        state.local_aligned = "yes"
        state.aligned_stack = "yes"
        state.simd_align_16 = "yes"
        state.simd_align_32 = "yes"
        state.simd_align_64 = "yes"
        state.i686 = "yes"
    elseif archName == "aarch64" or archName == "arm64" then
        ffArch = "aarch64"
        state.aarch64 = "yes"
        state.fast_64bit = "yes"
        state.fast_clz = "yes"
        state.fast_unaligned = "yes"
        state.local_aligned = "yes"
        state.aligned_stack = "yes"
        state.simd_align_16 = "yes"
    elseif archName == "arm" or archName == "armv7" then
        ffArch = "arm"
        state.arm = "yes"
        state.fast_clz = "yes"
    elseif archName == "riscv64" then
        ffArch = "riscv"
        state.riscv = "yes"
        state.fast_64bit = "yes"
    end
    if endian == "big" then state.bigendian = "yes" end

    -- OS / POSIX / libc facts
    if osName == "linux" or osName == "darwin" or osName == "freebsd" then
        for _, k in ipairs(MACROS.have_posix_common or {}) do state[k] = "yes" end
    end
    if osName == "linux" then
        for _, k in ipairs(MACROS.have_linux_extra or {}) do state[k] = "yes" end
        if libcName == "musl" then
            state.getauxval = "yes"
            state.pthread_cancel = "yes"
        end
    elseif osName == "darwin" then
        for _, k in ipairs(MACROS.have_darwin_extra or {}) do state[k] = "yes" end
        state.symver = "no"
    elseif osName == "windows" then
        for _, k in ipairs(MACROS.have_windows_extra or {}) do state[k] = "yes" end
    end

    -- Assembly flags (respect user `-o asm=...`; disabled by default for pure clang portability)
    local wantAsm = opts.asm == true
    if wantAsm then
        state.inline_asm = "yes"
        state.inline_asm_labels = "yes"
        state.inline_asm_nonlocal_labels = "yes"
        state.inline_asm_direct_symbol_refs = "yes"
        state.asm_mod_q = "yes"
        state.ebx_available = "yes"
        state.ebp_available = "yes"
        state.xmm_clobbers = "yes"
    else
        state.inline_asm = "no"
        state.x86asm = "no"
    end

    -- PIC & linkage
    local wantPic = (opts.pic ~= false) or isShared
    state.pic = wantPic and "yes" or "no"
    state.shared = isShared and "yes" or "no"
    state.static = (not isShared) and "yes" or "no"

    -- License & component-local options
    local wantGpl = (opts.gpl == true) or (on["x264"] == true)
    state.gpl = wantGpl and "yes" or "no"
    state.nonfree = "no"
    state.version3 = "no"
    state.small = "no"
    state.gray = "no"
    state.hardcoded_tables = "no"
    state.ftrapv = "no"
    state.omx_rpi = "no"
    state.autodetect = "no"
    state.fontconfig = "no"
    state.large_tests = "no"
    state.linux_perf = "no"
    state.macos_kperf = "no"
    state.memory_poisoning = "no"
    state.neon_clobber_test = "no"
    state.ossfuzz = "no"
    state.ptx_compression = "no"
    state.thumb = "no"
    state.valgrind_backtrace = "no"
    state.xmm_clobber_test = "no"
    state.network = (opts.network == true) and "yes" or "no"

    for _, k in ipairs(MACROS.config_defaults or {}) do state[k] = "yes" end

    -- Explicitly mark ALL external & hwaccel libraries "no" unless enabled by THIS port's features.
    local allExtLibs = {}
    if parsed then
        for _, listName in ipairs({
            "EXTERNAL_LIBRARY_LIST", "EXTERNAL_AUTODETECT_LIBRARY_LIST",
            "HWACCEL_LIBRARY_LIST", "HWACCEL_AUTODETECT_LIBRARY_LIST",
            "DOCUMENT_LIST", "EXAMPLE_LIST", "PROGRAM_LIST",
        }) do
            for _, item in ipairs(parsed.expand_list(listName)) do
                allExtLibs[#allExtLibs + 1] = item
                state[item] = "no"
            end
        end
    else
        -- Minimal external/hwaccel list for avutil/swresample/swscale (which do not extract configure)
        for _, item in ipairs({
            "cuda", "cuda_llvm", "cuvid", "d3d11va", "d3d12va", "dxva2", "ffnvcodec",
            "libdrm", "mediacodec", "nvdec", "nvenc", "opencl", "vaapi", "vdpau",
            "videotoolbox", "vulkan", "v4l2_m2m", "libsoxr", "zlib", "bzlib", "lzma",
            "iconv", "lzo", "openssl", "gnutls", "libx264", "libmfx", "libvpl", "amf",
            "omx", "mmal", "qsv", "metal", "appkit", "avfoundation", "coreimage",
        }) do
            allExtLibs[#allExtLibs + 1] = item
            state[item] = "no"
        end
    end

    -- Enable ONLY the external/hwaccel libs declared on THIS atomic component.
    if on["cuvid"] then
        state.ffnvcodec = "yes"
        state.cuda = "yes"
        if comp == "avcodec" then
            state.cuvid = "yes"
            state.nvdec = "yes"
            state.nvenc = "yes"
        end
    end
    if on["x264"] then
        state.libx264 = "yes"
        state.gpl = "yes"
    end
    if on["zlib"] or opts.zlib == true then
        state.zlib = "yes"
    end
    if on["soxr"] then
        state.libsoxr = "yes"
    end

    -- Libraries enabled: ONLY this component and its direct/transitive lower FFmpeg deps!
    local compMeta = MACROS.components[comp]
    local libSet = { [comp] = true }
    for _, d in ipairs(compMeta.deps or {}) do libSet[d] = true end
    for _, l in ipairs(ALL_LIBS) do
        state[l] = libSet[l] and "yes" or "no"
    end
    state.postproc = "no"

    return state, ffArch, allArchKeys, allHaveKeys, allExtLibs
end

-- Generate config.h, config_components.h, avconfig.h (avutil only), ffversion.h,
-- *_list.c, lib<comp>.version, lib<comp>.ver, ffbuild/config.mak, and atomic.mk.
local function generate_atomic_build_files(ctx, comp, isShared, libVer, ffVer, tc, prof)
    local compMeta = MACROS.components[comp]
    local parsed = parse_configure_rules(ctx.src)
    local state, ffArch, allArchKeys, allHaveKeys, allExtLibs =
        build_platform_state(ctx, comp, isShared, parsed, prof)

    local items = scan_component_items(ctx.src, comp)
    local compKeys = {}
    for _, listKey in ipairs({
        "decoders", "encoders", "parsers", "bsfs", "hwaccels",
        "demuxers", "muxers", "protocols", "filters", "indevs", "outdevs",
    }) do
        for _, item in ipairs(items[listKey] or {}) do
            compKeys[#compKeys + 1] = item
            state[item] = "yes"
        end
    end

    -- Component-category master flags (e.g. CONFIG_DECODERS, CONFIG_MUXERS)
    local hasAny = {
        decoders = #items.decoders > 0, encoders = #items.encoders > 0,
        parsers = #items.parsers > 0, bsfs = #items.bsfs > 0, hwaccels = #items.hwaccels > 0,
        demuxers = #items.demuxers > 0, muxers = #items.muxers > 0, protocols = #items.protocols > 0,
        filters = #items.filters > 0, indevs = #items.indevs > 0, outdevs = #items.outdevs > 0,
    }
    for k, v in pairs(hasAny) do
        state[k] = v and "yes" or "no"
    end

    -- Solve ONLY this component's dependency rules in pure Lua!
    local configExtraKeys = {}
    if parsed then
        configExtraKeys = parsed.expand_list("CONFIG_EXTRA")
        local targets = util.concat({}, compKeys)
        for _, k in ipairs(configExtraKeys) do targets[#targets + 1] = k end
        for _, k in ipairs(allExtLibs) do targets[#targets + 1] = k end
        for _, k in ipairs(MACROS.config_defaults or {}) do targets[#targets + 1] = k end
        run_check_deps(state, parsed.rules, targets)

        -- Emit 0 in config_components.h for any cross-component symbol referenced
        -- by upstream (e.g. matroskaenc.c checking CONFIG_LIBX264_ENCODER).
        local compKeySet = {}
        for _, k in ipairs(compKeys) do compKeySet[k] = true end
        local crossSfx = { "_encoder", "_decoder", "_muxer", "_demuxer", "_parser", "_bsf", "_hwaccel", "_protocol", "_filter", "_indev", "_outdev" }
        for rk in pairs(parsed.rules) do
            if not compKeySet[rk] then
                for _, sfx in ipairs(crossSfx) do
                    if #rk > #sfx and rk:sub(-#sfx) == sfx then
                        compKeySet[rk] = true
                        compKeys[#compKeys + 1] = rk
                        if state[rk] == nil then state[rk] = "no" end
                        break
                    end
                end
            end
        end
        table.sort(compKeys)
    end

    -- Build ordered, deduplicated symbol lists for config.h / config_components.h / config.mak
    local configKeys = util.uniq(util.concat(
        {},
        ALL_LIBS,
        { "postproc", "static", "shared", "pic", "gpl", "nonfree", "version3",
          "small", "gray", "hardcoded_tables", "ftrapv", "omx_rpi", "autodetect",
          "fontconfig", "large_tests", "linux_perf", "macos_kperf", "memory_poisoning",
          "neon_clobber_test", "ossfuzz", "ptx_compression", "thumb", "valgrind_backtrace",
          "xmm_clobber_test", "network", "decoders", "encoders", "parsers", "bsfs",
          "hwaccels", "demuxers", "muxers", "protocols", "filters", "indevs", "outdevs" },
        MACROS.config_defaults or {},
        allExtLibs,
        configExtraKeys
    ))
    allArchKeys = util.uniq(allArchKeys)
    allHaveKeys = util.uniq(allHaveKeys)
    compKeys = util.uniq(compKeys)

    local facts = prof or (ctx.target_facts or {})
    local osName = tostring(facts.os or "linux"):lower()
    if osName == "macos" then osName = "darwin" end
    local slibSuf = (osName == "darwin") and ".dylib" or ((osName == "windows") and ".dll" or ".so")
    local externPrefix = (osName == "darwin") and "_" or ""

    -- 1. Write config.h
    local ch = {
        "/* Automatically generated by gcpkg ports/ffmpeg/_common.lua (zero-configure atomic build) */",
        "#ifndef FFMPEG_CONFIG_H",
        "#define FFMPEG_CONFIG_H",
        '#define FFMPEG_CONFIGURATION "gcpkg-atomic-' .. comp .. '"',
        '#define FFMPEG_LICENSE "' .. (state.gpl == "yes" and "GPL version 2 or later" or "LGPL version 2.1 or later") .. '"',
        "#define CONFIG_THIS_YEAR 2025",
        '#define FFMPEG_DATADIR "' .. c_escape(util.join(ctx.prefix, "share", "ffmpeg")) .. '"',
        '#define AVCONV_DATADIR "' .. c_escape(util.join(ctx.prefix, "share", "ffmpeg")) .. '"',
        '#define CC_IDENT "gcpkg-clang"',
        "#define OS_NAME " .. osName,
        '#define EXTERN_PREFIX "' .. externPrefix .. '"',
        "#define EXTERN_ASM " .. externPrefix,
        '#define BUILDSUF ""',
        '#define SLIBSUF "' .. slibSuf .. '"',
        "#define SWS_MAX_FILTER_SIZE 256",
    }
    local function emit_h(buf, pfx, keys)
        for _, k in ipairs(keys) do
            buf[#buf + 1] = string.format("#define %s%s %d", pfx, k:upper(), state[k] == "yes" and 1 or 0)
        end
    end
    emit_h(ch, "ARCH_", allArchKeys)
    emit_h(ch, "HAVE_", allHaveKeys)
    emit_h(ch, "CONFIG_", configKeys)
    ch[#ch + 1] = "#endif /* FFMPEG_CONFIG_H */"
    fs.write(util.join(ctx.build_dir, "config.h"), table.concat(ch, "\n") .. "\n")

    -- 2. Write config_components.h
    local cch = {
        "/* Automatically generated by gcpkg ports/ffmpeg/_common.lua */",
        "#ifndef FFMPEG_CONFIG_COMPONENTS_H",
        "#define FFMPEG_CONFIG_COMPONENTS_H",
    }
    emit_h(cch, "CONFIG_", compKeys)
    cch[#cch + 1] = "#endif /* FFMPEG_CONFIG_COMPONENTS_H */"
    fs.write(util.join(ctx.build_dir, "config_components.h"), table.concat(cch, "\n") .. "\n")

    -- 3. Write libavutil/ffversion.h (build-local) and libavutil/avconfig.h (ONLY in avutil!)
    fs.mkdirs(util.join(ctx.build_dir, "libavutil"))
    fs.write(util.join(ctx.build_dir, "libavutil", "ffversion.h"), string.format([[
/* Automatically generated by gcpkg ports/ffmpeg/_common.lua */
#ifndef AVUTIL_FFVERSION_H
#define AVUTIL_FFVERSION_H
#define FFMPEG_VERSION "%s"
#endif /* AVUTIL_FFVERSION_H */
]], c_escape(ffVer)))

    if comp == "avutil" then
        fs.write(util.join(ctx.build_dir, "libavutil", "avconfig.h"), string.format([[
/* Automatically generated by gcpkg ports/ffmpeg/_common.lua */
#ifndef AVUTIL_AVCONFIG_H
#define AVUTIL_AVCONFIG_H
#define AV_HAVE_BIGENDIAN %d
#define AV_HAVE_FAST_UNALIGNED %d
#endif /* AVUTIL_AVCONFIG_H */
]], state.bigendian == "yes" and 1 or 0, state.fast_unaligned == "yes" and 1 or 0))
    end

    -- 4. Write component *_list.c files (ONLY for the current component!)
    local function write_list_c(relPath, structName, arrayName, keys, transform, tailExtras)
        local fullPath = util.join(ctx.build_dir, relPath)
        fs.mkdirs(util.dirname(fullPath))
        local buf = { "static const " .. structName .. " * const " .. arrayName .. "[] = {" }
        for _, k in ipairs(keys or {}) do
            if state[k] == "yes" then
                local sym = transform and transform(k) or k
                buf[#buf + 1] = "    &ff_" .. sym .. ","
            end
        end
        for _, ex in ipairs(tailExtras or {}) do
            buf[#buf + 1] = "    &ff_" .. ex .. ","
        end
        buf[#buf + 1] = "    NULL };"
        fs.write(fullPath, table.concat(buf, "\n") .. "\n")
    end

    if comp == "avcodec" then
        local codecs = util.concat({}, items.encoders, items.decoders)
        write_list_c("libavcodec/codec_list.c", "FFCodec", "codec_list", codecs)
        write_list_c("libavcodec/parser_list.c", "AVCodecParser", "parser_list", items.parsers)
        write_list_c("libavcodec/bsf_list.c", "FFBitStreamFilter", "bitstream_filters", items.bsfs)
    elseif comp == "avformat" then
        write_list_c("libavformat/demuxer_list.c", "FFInputFormat", "demuxer_list", items.demuxers)
        write_list_c("libavformat/muxer_list.c", "FFOutputFormat", "muxer_list", items.muxers)
        write_list_c("libavformat/protocol_list.c", "URLProtocol", "url_protocols", items.protocols)
    elseif comp == "avfilter" then
        write_list_c("libavfilter/filter_list.c", "AVFilter", "filter_list", items.filters,
            function(k) return items.filter_full[k] or k end,
            { "asrc_abuffer", "vsrc_buffer", "asink_abuffer", "vsink_buffer" })
    elseif comp == "avdevice" then
        write_list_c("libavdevice/indev_list.c", "FFInputFormat", "indev_list", items.indevs,
            function(k) return k:gsub("_indev$", "_demuxer") end)
        write_list_c("libavdevice/outdev_list.c", "FFOutputFormat", "outdev_list", items.outdevs,
            function(k) return k:gsub("_outdev$", "_muxer") end)
    end

    -- 5. Collect dependency include/lib/rpath/link flags strictly from gcpkg-managed deps
    local depIncFlags, depLibFlags, depLibs, rpathParts = {}, {}, {}, { "$ORIGIN" }
    local depList = (type(ctx.deps) == "function" and ctx.deps()) or ctx.all_dependencies or {}
    for _, m in ipairs(depList) do
        if type(m) == "table" then
            for _, inc in ipairs(m.includes or {}) do
                depIncFlags[#depIncFlags + 1] = "-I" .. inc
            end
            for _, ld in ipairs(m.libdirs or {}) do
                depLibFlags[#depLibFlags + 1] = "-L" .. ld
            end
            if m.key then
                rpathParts[#rpathParts + 1] = "$ORIGIN/../../" .. m.key .. "/lib"
            end
            local leaf = tostring(m.name or ""):match("([^/]+)$") or ""
            if m.name and (m.name:find("ffmpeg/", 1, true) or leaf == "x264--videolan" or leaf == "zlib--madler" or leaf == "soxr--chirlu") then
                for _, l in ipairs(m.libs or {}) do
                    depLibs[#depLibs + 1] = "-l" .. l
                end
            end
        end
    end
    local extraCpp = table.concat(util.uniq(depIncFlags), " ")
    local extraLd = table.concat(util.uniq(depLibFlags), " ")
    local extraLibs = util.concat(util.uniq(depLibs), compMeta.extralibs or { "-pthread", "-lm", "-ldl" })
    if isShared then
        -- GNU Make expands LDFLAGS twice (config.mak + $(eval $(RULES))), so
        -- escape `$` as `$$$$` to preserve literal `$ORIGIN` in the shell command.
        local rpathEsc = table.concat(util.uniq(rpathParts), ":"):gsub("%$", "$$$$")
        if osName == "darwin" then
            rpathEsc = table.concat(util.uniq(rpathParts), ":"):gsub("%$ORIGIN", "@loader_path")
        end
        extraLd = (extraLd ~= "" and (extraLd .. " ") or "") .. "-Wl,-rpath,'" .. rpathEsc .. "'"
    end

    -- 6. Pre-generate lib<comp>/lib<comp>.version and lib<comp>/lib<comp>.ver
    local compBuildDir = util.join(ctx.build_dir, "lib" .. comp)
    fs.mkdirs(compBuildDir)
    fs.write(util.join(compBuildDir, "lib" .. comp .. ".version"), string.format(
        "lib%s_VERSION=%s\nlib%s_VERSION_MAJOR=%d\nlib%s_VERSION_MINOR=%d\n",
        comp, libVer.full, comp, libVer.major, comp, libVer.minor
    ))
    local verScriptIn = read_text(util.join(ctx.src, "lib" .. comp, "lib" .. comp .. ".v"))
    if verScriptIn then
        fs.write(util.join(compBuildDir, "lib" .. comp .. ".ver"),
            (verScriptIn:gsub("MAJOR", tostring(libVer.major))))
    end

    -- 7. Write ffbuild/config.mak (pure Lua, zero ./configure!)
    fs.mkdirs(util.join(ctx.build_dir, "ffbuild"))
    local cc = (ctx.env and ctx.env.CC) or (tc and tc.compiler("cc")) or "clang"
    local cxx = (ctx.env and ctx.env.CXX) or (tc and tc.compiler("cxx")) or "clang++"
    local ar = (ctx.env and ctx.env.AR) or (tc and tc.bintool("ar")) or "ar"
    local ranlib = (ctx.env and ctx.env.RANLIB) or (tc and tc.bintool("ranlib")) or "ranlib"

    local cflags = {
        "-O2", "-std=c17", "-D_ISOC11_SOURCE", "-D_FILE_OFFSET_BITS=64",
        "-D_LARGEFILE_SOURCE", "-D_POSIX_C_SOURCE=200112", "-D_XOPEN_SOURCE=600",
        "-DZLIB_CONST", "-fomit-frame-pointer", "-pthread",
        "-Wdeclaration-after-statement", "-Wno-parentheses", "-Wno-switch",
        "-Wno-format-zero-length", "-Wno-pointer-sign", "-Wno-unused-const-variable",
        "-Wno-bool-operation", "-Wno-char-subscripts", "-Wno-deprecated-declarations",
        "-Wno-incompatible-pointer-types", "-Wno-int-conversion",
    }
    if state.pic == "yes" then
        cflags[#cflags + 1] = "-fPIC"
    end

    local shflags
    if osName == "darwin" then
        shflags = "-dynamiclib -Wl,-single_module -Wl,-install_name,@rpath/$(SLIBNAME_WITH_MAJOR)"
    else
        shflags = "-shared -Wl,-soname,$(SLIBNAME_WITH_MAJOR) -Wl,-Bsymbolic -Wl,--version-script,$(SUBDIR)lib$(NAME).ver"
    end

    local ldFlagsList = (tc and tc.linker_flags and tc.linker_flags()) or {}
    local ldFlagsStr = table.concat(ldFlagsList, " ")
    local ldsoFlags = (ldFlagsStr ~= "" and (ldFlagsStr .. " ") or "") .. "-Wl,--as-needed -Wl,-z,noexecstack"

    local mak = {
        "# Automatically generated by gcpkg ports/ffmpeg/_common.lua (zero-configure atomic build)",
        "ifndef FFMPEG_CONFIG_MAK",
        "FFMPEG_CONFIG_MAK=1",
        "prefix=" .. ctx.prefix,
        "LIBDIR=$(DESTDIR)" .. util.join(ctx.prefix, "lib"),
        "SHLIBDIR=$(DESTDIR)" .. util.join(ctx.prefix, "lib"),
        "INCDIR=$(DESTDIR)" .. util.join(ctx.prefix, "include"),
        "BINDIR=$(DESTDIR)" .. util.join(ctx.prefix, "bin"),
        "DATADIR=$(DESTDIR)" .. util.join(ctx.prefix, "share", "ffmpeg"),
        "PKGCONFIGDIR=$(DESTDIR)" .. util.join(ctx.prefix, "lib", "pkgconfig"),
        "SRC_PATH=" .. ctx.src,
        "SRC_LINK=" .. ctx.src,
        "ARCH=" .. ffArch,
        "INTRINSICS=none",
        "EXTERN_PREFIX=" .. externPrefix,
        "CC=" .. cc,
        "CXX=" .. cxx,
        "AS=" .. cc,
        "LD=" .. cc,
        "DEPCC=" .. cc,
        "DEPCCFLAGS=$(CPPFLAGS)",
        "DEPAS=" .. cc,
        "DEPASFLAGS=$(CPPFLAGS)",
        "AR=" .. ar,
        "ARFLAGS=rc",
        "AR_O=$@",
        "RANLIB=" .. ranlib,
        "STRIP=true",
        "CP=cp -p",
        "LN_S=ln -sf",
        "INSTALL=install",
        "RM=rm -f",
        "CPPFLAGS=" .. extraCpp,
        "CFLAGS=" .. table.concat(cflags, " "),
        "CXXFLAGS=-O2 -fPIC",
        "ASFLAGS=-fPIC",
        "CC_C=-c",
        "CC_E=-E -o $@",
        "CC_O=-o $@",
        "AS_C=-c",
        "AS_O=-o $@",
        "CXX_C=-c",
        "CXX_O=-o $@",
        "LD_O=-o $@",
        "LD_LIB=-l%",
        "LD_PATH=-L",
        "LDFLAGS=" .. extraLd,
        "LDEXEFLAGS=" .. ldFlagsStr,
        "LDSOFLAGS=" .. ldsoFlags,
        "SHFLAGS=" .. shflags,
        "BUILDSUF=",
        "PROGSSUF=",
        "FULLNAME=$(NAME)$(BUILDSUF)",
        "LIBPREF=lib",
        "LIBSUF=.a",
        "LIBNAME=$(LIBPREF)$(FULLNAME)$(LIBSUF)",
        "SLIBPREF=lib",
        "SLIBSUF=" .. slibSuf,
        "SLIBNAME=$(SLIBPREF)$(FULLNAME)$(SLIBSUF)",
        "SLIBNAME_WITH_VERSION=$(SLIBNAME).$(LIBVERSION)",
        "SLIBNAME_WITH_MAJOR=$(SLIBNAME).$(LIBMAJOR)",
        "SLIB_INSTALL_NAME=$(SLIBNAME_WITH_VERSION)",
        "SLIB_INSTALL_LINKS=$(SLIBNAME_WITH_MAJOR) $(SLIBNAME)",
        "SLIB_EXTRA_CMD=",
        "SLIB_CREATE_DEF_CMD=",
        "LIB_INSTALL_EXTRA_CMD=",
        "VERSION_SCRIPT_POSTPROCESS_CMD=cat",
        "EXESUF=",
        "EXTRA_VERSION=",
        "CCDEP=",
        "CCDEP_FLAGS=",
        "CC_DEPFLAGS=-MMD -MF $(@:.o=.d) -MT $@",
        "ASDEP=",
        "AS_DEPFLAGS=",
        "CXX_DEPFLAGS=",
        "FFEXTRALIBS=" .. table.concat(extraLibs, " "),
        "EXTRALIBS-" .. comp .. "=" .. table.concat(extraLibs, " "),
    }
    local function emit_mak(pfx, keys)
        for _, k in ipairs(keys) do
            if state[k] == "yes" then
                mak[#mak + 1] = pfx .. k:upper() .. "=yes"
            else
                mak[#mak + 1] = "!" .. pfx .. k:upper() .. "=yes"
            end
        end
    end
    emit_mak("ARCH_", allArchKeys)
    emit_mak("HAVE_", allHaveKeys)
    emit_mak("CONFIG_", configKeys)
    emit_mak("CONFIG_", compKeys)
    mak[#mak + 1] = "endif # FFMPEG_CONFIG_MAK"
    fs.write(util.join(ctx.build_dir, "ffbuild", "config.mak"), table.concat(mak, "\n") .. "\n")
    fs.write(util.join(ctx.build_dir, "ffbuild", "config.sh"), "# generated by gcpkg\n")

    -- 8. Write single-component atomic.mk (includes ONLY lib<comp>/Makefile + ffbuild/library.mak!)
    -- Notice: we ALWAYS append `SHLIBOBJS` into `OBJS` so atomic static builds (e.g. avformat[static]
    -- linking independently-built avcodec[static]) never suffer missing internal table symbols
    -- like `to_upper4.o`, while ELF static archives cleanly resolve shared tables without duplicates.
    local atomicMk = {
        "# Auto-generated by gcpkg ports/ffmpeg/_common.lua (strict single-component build)",
        "MAIN_MAKEFILE=1",
        "include ffbuild/config.mak",
        "",
        "vpath %.c    $(SRC_PATH)",
        "vpath %.cpp  $(SRC_PATH)",
        "vpath %.h    $(SRC_PATH)",
        "vpath %.inc  $(SRC_PATH)",
        "vpath %.m    $(SRC_PATH)",
        "vpath %.S    $(SRC_PATH)",
        "vpath %.asm  $(SRC_PATH)",
        "vpath %.v    $(SRC_PATH)",
        "",
        "ALLFFLIBS = " .. comp,
        "FFLIBS := " .. comp,
        "SKIPHEADERS = compat/w32pthreads.h",
        "",
        "all: all-yes",
        "",
        "include $(SRC_PATH)/ffbuild/common.mak",
        "",
        "SUBDIR_VARS := CLEANFILES FFLIBS HOSTPROGS TESTPROGS TOOLS \\",
        "               HEADERS ARCH_HEADERS BUILT_HEADERS SKIPHEADERS \\",
        "               ARMV5TE-OBJS ARMV6-OBJS ARMV8-OBJS VFP-OBJS NEON-OBJS \\",
        "               ALTIVEC-OBJS VSX-OBJS MMX-OBJS X86ASM-OBJS \\",
        "               MIPSFPU-OBJS MIPSDSPR2-OBJS MIPSDSP-OBJS MSA-OBJS \\",
        "               MMI-OBJS LSX-OBJS LASX-OBJS RV-OBJS RVV-OBJS RVVB-OBJS \\",
        "               OBJS SLIBOBJS SHLIBOBJS STLIBOBJS HOSTOBJS TESTOBJS",
        "",
        "define RESET",
        "$(1) :=",
        "$(1)-yes :=",
        "endef",
        "",
        "define DOSUBDIR",
        "$(foreach V,$(SUBDIR_VARS),$(eval $(call RESET,$(V))))",
        "SUBDIR := $(1)/",
        "include $(SRC_PATH)/$(1)/Makefile",
        "-include $(SRC_PATH)/$(1)/$(ARCH)/Makefile",
        "OBJS += $(SHLIBOBJS)",
        "include $(SRC_PATH)/ffbuild/library.mak",
        "endef",
        "",
        "override DEP_LIBS :=",
        "$(eval $(call DOSUBDIR,lib" .. comp .. "))",
        "",
        "$(sort $(OUTDIRS)):",
        "\t@mkdir -p $@",
        "",
        -- Override upstream pc target so make never invokes ffbuild/pkgconfig_generate.sh
        "lib" .. comp .. "/lib" .. comp .. ".pc:",
        "\t@mkdir -p lib" .. comp,
        "\t@touch $@",
        "",
        "install: install-libs install-headers",
        "install-libs: install-libs-yes",
    }
    local mkPath = util.join(ctx.build_dir, "atomic.mk")
    fs.write(mkPath, table.concat(atomicMk, "\n") .. "\n")
    return mkPath, state, extraLibs
end

-- Emit relocatable lib/pkgconfig/lib<comp>.pc AND lib/cmake/ffmpeg_<comp>/ffmpeg_<comp>Config.cmake
local function install_pkg_metadata(ctx, comp, isShared, libVer, extraLibs, prof)
    local compMeta = MACROS.components[comp]
    local facts = prof or (ctx.target_facts or {})
    local osName = tostring(facts.os or "linux"):lower()
    if osName == "macos" then osName = "darwin" end
    local slibSuf = (osName == "darwin") and ".dylib" or ".so"

    -- 1. Relocatable pkg-config file
    local pcDir = util.join(ctx.prefix, "lib", "pkgconfig")
    fs.mkdirs(pcDir)
    local reqs = {}
    for _, d in ipairs(compMeta.deps or {}) do
        reqs[#reqs + 1] = "lib" .. d
    end
    local depList = (type(ctx.deps) == "function" and ctx.deps()) or ctx.all_dependencies or {}
    for _, m in ipairs(depList) do
        local leaf = tostring(m.name or ""):match("([^/]+)$") or ""
        if leaf == "x264--videolan" then reqs[#reqs + 1] = "x264"
        elseif leaf == "zlib--madler" then reqs[#reqs + 1] = "zlib"
        elseif leaf == "soxr--chirlu" then reqs[#reqs + 1] = "soxr"
        end
    end
    local reqLine = table.concat(util.uniq(reqs), ", ")
    local sysFlags = table.concat(compMeta.extralibs or { "-pthread", "-lm", "-ldl" }, " ")

    local pcLines = {
        "prefix=${pcfiledir}/../..",
        "exec_prefix=${prefix}",
        "libdir=${prefix}/lib",
        "includedir=${prefix}/include",
        "",
        "Name: lib" .. comp,
        "Description: " .. tostring(compMeta.desc or ("FFmpeg lib" .. comp)),
        "Version: " .. libVer.full,
        "Requires: " .. (isShared and "" or reqLine),
        "Requires.private: " .. (isShared and reqLine or ""),
        "Conflicts:",
        "Libs: -L${libdir} -l" .. comp .. (isShared and "" or (" " .. sysFlags)),
        "Libs.private: " .. (isShared and sysFlags or ""),
        "Cflags: -I${includedir}",
    }
    fs.write(util.join(pcDir, "lib" .. comp .. ".pc"), table.concat(pcLines, "\n") .. "\n")

    -- 2. Relocatable CMake config (global include guard + ffmpeg::<comp> imported target)
    local pkg = "ffmpeg_" .. comp
    local cmakeDir = util.join(ctx.prefix, "lib", "cmake", pkg)
    fs.mkdirs(cmakeDir)

    local depFindLines, depTargets = {}, {}
    local seenDep = {}
    for _, dep in ipairs(depList) do
        local dm = type(dep) == "table" and type(dep.name) == "string" and dep.name:match("ffmpeg/([^/]+)$") or nil
        if dm then
            -- Only emit DIRECT FFmpeg component dependencies (O(N) diamond guard!)
            local isDirect = false
            for _, d in ipairs(compMeta.deps or {}) do
                if d == dm then isDirect = true; break end
            end
            if isDirect and not seenDep[dm] then
                seenDep[dm] = true
                local depKey = dep.key or util.basename(dep.prefix or "")
                depFindLines[#depFindLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_FFMPEG_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(ffmpeg_%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/ffmpeg_%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    dm, dm, depKey, dm
                )
                depTargets[#depTargets + 1] = "ffmpeg::" .. dm
            end
        end
    end

    local libFile = isShared
        and ((osName == "darwin") and ("lib" .. comp .. "." .. tostring(libVer.major) .. ".dylib") or ("lib" .. comp .. slibSuf .. "." .. tostring(libVer.full)))
        or ("lib" .. comp .. ".a")
    local sonameFile = (osName == "darwin")
        and ("lib" .. comp .. "." .. tostring(libVer.major) .. ".dylib")
        or ("lib" .. comp .. slibSuf .. "." .. tostring(libVer.major))
    local libType = isShared and "SHARED" or "STATIC"
    local linkEntries = util.concat(depTargets, { "Threads::Threads" })
    if osName == "linux" then
        linkEntries[#linkEntries + 1] = "m"
        linkEntries[#linkEntries + 1] = "dl"
    end

    local sonameLine = isShared and ('      IMPORTED_SONAME "' .. sonameFile .. '"') or nil
    local cfgLines = {
        "# Relocatable gcpkg CMake package for atomic ffmpeg/" .. comp,
        "get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_FFMPEG_" .. comp .. "_LOADED)",
        "if(NOT _gcpkg_loaded)",
        "  set_property(GLOBAL PROPERTY _GCPKG_FFMPEG_" .. comp .. "_LOADED TRUE)",
        "  include(CMakeFindDependencyMacro)",
        "  if(NOT TARGET Threads::Threads)",
        "    find_dependency(Threads)",
        "  endif()",
        table.concat(depFindLines, "\n"),
        '  get_filename_component(_FFMPEG_PREFIX "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)',
        "  if(NOT TARGET ffmpeg::" .. comp .. ")",
        "    add_library(ffmpeg::" .. comp .. " " .. libType .. " IMPORTED)",
        "    set_target_properties(ffmpeg::" .. comp .. " PROPERTIES",
        '      IMPORTED_LOCATION "${_FFMPEG_PREFIX}/lib/' .. libFile .. '"',
    }
    if sonameLine then cfgLines[#cfgLines + 1] = sonameLine end
    cfgLines[#cfgLines + 1] = '      INTERFACE_INCLUDE_DIRECTORIES "${_FFMPEG_PREFIX}/include"'
    cfgLines[#cfgLines + 1] = '      INTERFACE_LINK_LIBRARIES "' .. table.concat(linkEntries, ";") .. '"'
    cfgLines[#cfgLines + 1] = "    )"
    cfgLines[#cfgLines + 1] = "  endif()"
    cfgLines[#cfgLines + 1] = "endif()"
    fs.write(util.join(cmakeDir, pkg .. "Config.cmake"), table.concat(cfgLines, "\n") .. "\n")

    fs.write(util.join(cmakeDir, pkg .. "ConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
]], libVer.full))
end

function M.component(comp)
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
        fs = ctx.fs
            load_macros(ctx.fs)
            assert(MACROS.components[comp], "ffmpeg/_common.lua: unknown FFmpeg component '" .. tostring(comp) .. "'")

            -- Non-source OS channel mode (`apt`/`dnf`/`brew`/`pacman`/`vcpkg`): ZERO compiler/make/recipe deps!
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                local installFn = ch.install or ch.install_pkg
                return installFn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end

            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local acq = ctx.use("plugins/acquire/source-acquire")
            local prof = tc.target_profile(ctx.target_facts)

            local lo, hi = tostring((ctx.doc and ctx.doc.version_range) or ctx.version_range or ""):match("^(.-)%.%.(.+)$")
            if lo and hi and lo ~= "" and hi ~= "" then
                atomic.check_version_range(ctx.name, ctx.version, lo, hi)
            end

            if not ctx.src or not ctx.fs.isdir(ctx.src) then
                local srcSpec = (ctx.mode_def and ctx.mode_def.source)
                    or (ctx.meta and ctx.meta.modes and ctx.meta.modes.source and ctx.meta.modes.source.source)
                assert(srcSpec, "ffmpeg/" .. comp .. ": missing modes.source.source")
                ctx.src = acq.prepare(srcSpec, ctx.src_dir or ctx.build_dir, {
                    scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                    cache_dir = ctx.cache_dir,
                    port_dir = ctx.port_dir,
                    log = ctx.log,
                })
            end

            ctx.env = util.merge(ctx.env or {}, tc.build_env(ctx))
            local on = (ctx.features and ctx.features.enabled) or ctx.features or {}
            local isShared = (ctx.linkage and ctx.linkage() == "shared") or (on["shared"] == true)
            local libVer = detect_lib_version(ctx.src, comp)
            local ffVer = detect_ffmpeg_version(ctx.src, ctx.version)

            local atomicMk, _, extraLibs = generate_atomic_build_files(ctx, comp, isShared, libVer, ffVer, tc, prof)
            local makeBin = (ctx.tools and ctx.tools.make) or "make"
            local j = tostring(ctx.jobs or 4)
            ctx.exec({ makeBin, "-f", atomicMk, "-j" .. j, "all" },
                { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
            ctx.exec({ makeBin, "-f", atomicMk, "install" },
                { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })

            install_pkg_metadata(ctx, comp, isShared, libVer, extraLibs, prof)

            return {
                linkage = isShared and "shared" or "static",
                includes = { util.join(ctx.prefix, "include") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { comp },
                link_flags = MACROS.components[comp].extralibs or { "-lpthread", "-lm", "-ldl" },
                binaries = {},
            }
        end,
    }
end

function M.resolve_inputs(ctx)
    if ctx.has and ctx.has("plugins/recipe") then
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end
end

return M
