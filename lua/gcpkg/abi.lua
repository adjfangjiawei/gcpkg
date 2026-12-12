-- gcpkg.abi -- Pure microkernel ABI profile, 4-ring dependency taxonomy,
-- data-driven ISA partial order, numeric version comparison, and 4-tier
-- compatibility-driven migration decision engine.
--
-- Microkernel contract:
--   Contains ZERO hardcoded libc names, C++ standard library names, compiler/
--   linker families, ISA tables, vendor SONAMEs, or hardware/driver checks.
--   All concrete rules are loaded dynamically from `<ports-root>/abi/rules.yaml`,
--   toolchain driver plugins, and hardware/SDK `probe.lua` plugins.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local M = {}

local rulesCache = nil
local customSonameRules = {}
local customCompatCheckers = {}

--------------------------------------------------------------------------------
-- 0. Declarative ABI Rules Registry (`<ports-root>/abi/rules.yaml`)

local function effective_roots(roots)
    if type(roots) == "table" and #roots > 0 then return roots end
    local okPort, port = pcall(require, "gcpkg.port")
    if okPort and port and port.get_roots then
        local r = port.get_roots()
        if type(r) == "table" and #r > 0 then return r end
    end
    local share = gcpkg and gcpkg.sys and gcpkg.sys.share and gcpkg.sys.share() or nil
    if share and share ~= "" then
        local out = {}
        local cp = util.join(share, "core-ports")
        if fs.isdir(cp) then out[#out + 1] = cp end
        local p = util.join(share, "ports")
        if fs.isdir(p) then out[#out + 1] = p end
        if #out > 0 then return out end
    end
    return {}
end

local function merge_map(dst, src)
    if type(src) ~= "table" then return end
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" and #v == 0 and #dst[k] == 0 then
            merge_map(dst[k], v)
        else
            dst[k] = util.deepcopy(v)
        end
    end
end

function M.rules(roots)
    if rulesCache and not roots then return rulesCache end
    local merged = {
        defaults_by_os = {},
        libc_aliases = {},
        libc_runtimes = {},
        stdlib_aliases = {},
        stdlib_runtimes = {},
        system_lib_dirs = {},
        multiarch_map = {},
        isa_flag_synonyms = {},
        isa_highlights = {},
        isa_arches = {},
        soname_rules = {},
    }
    local list = effective_roots(roots)
    for i = #list, 1, -1 do
        local p = util.join(list[i], "abi", "rules.yaml")
        if fs.isfile(p) then
            local ok, doc = pcall(yaml.parse_file, p)
            if ok and type(doc) == "table" then
                for _, k in ipairs({
                    "defaults_by_os", "libc_aliases", "libc_runtimes",
                    "stdlib_aliases", "stdlib_runtimes", "multiarch_map",
                    "isa_flag_synonyms", "isa_arches",
                }) do
                    merge_map(merged[k], doc[k])
                end
                if type(doc.system_lib_dirs) == "table" then
                    merged.system_lib_dirs = util.deepcopy(doc.system_lib_dirs)
                end
                if type(doc.isa_highlights) == "table" then
                    merged.isa_highlights = util.deepcopy(doc.isa_highlights)
                end
                if type(doc.soname_rules) == "table" then
                    for _, rule in ipairs(doc.soname_rules) do
                        if type(rule) == "table" and rule.pattern then
                            merged.soname_rules[#merged.soname_rules + 1] = {
                                pattern = tostring(rule.pattern),
                                ring = tonumber(rule.ring) or 2,
                                tag = tostring(rule.tag or "custom"),
                            }
                        end
                    end
                end
            end
        end
    end
    if not roots then rulesCache = merged end
    return merged
end

function M.reset_rules()
    rulesCache = nil
end

local function load_toolchain()
    local ok, tc = pcall(require, "gcpkg.toolchain")
    return ok and tc or nil
end

local function arch_key(arch)
    local a = tostring(arch or ""):lower()
    if a == "amd64" then return "x86_64" end
    if a == "arm64" then return "aarch64" end
    return a
end

--------------------------------------------------------------------------------
-- 1. Numeric version tuple comparison

function M.parse_version(v)
    if type(v) == "table" then return v end
    local s = tostring(v or "")
    local nums = {}
    for n in s:gmatch("(%d+)") do
        nums[#nums + 1] = tonumber(n) or 0
    end
    return nums
end

--- Compare numeric version tuples `a` and `b`: returns -1, 0, or 1.
function M.cmp_version(a, b)
    local va = M.parse_version(a)
    local vb = M.parse_version(b)
    local n = math.max(#va, #vb)
    for i = 1, n do
        local x = va[i] or 0
        local y = vb[i] or 0
        if x < y then return -1 end
        if x > y then return 1 end
    end
    return 0
end

function M.max_version(a, b)
    if not a or a == "" then return b end
    if not b or b == "" then return a end
    return M.cmp_version(a, b) >= 0 and a or b
end

--------------------------------------------------------------------------------
-- 2. Data-Driven CPU ISA Microarchitecture Partial Order

local function isa_arch_spec(arch)
    local r = M.rules()
    local key = arch_key(arch)
    return (r.isa_arches and (r.isa_arches[key] or r.isa_arches[tostring(arch or ""):lower()])) or nil
end

function M.normalize_isa(isa, arch)
    if not isa or isa == "" or isa == "default" then
        return "baseline"
    end
    local low = tostring(isa):lower():gsub("_", "-")
    if low == "native" or low == "baseline" then return low end
    local spec = isa_arch_spec(arch)
    if spec and type(spec.aliases) == "table" and spec.aliases[low] then
        return tostring(spec.aliases[low])
    end
    return low
end

function M.isa_rank(isa, arch)
    local norm = M.normalize_isa(isa, arch)
    if norm == "baseline" then return 1 end
    if norm == "native" then return 99 end
    local spec = isa_arch_spec(arch)
    local rec = spec and type(spec.levels) == "table" and spec.levels[norm] or nil
    return rec and tonumber(rec.rank) or 1
end

function M.isa_required_flags(isa, arch)
    local norm = M.normalize_isa(isa, arch)
    local spec = isa_arch_spec(arch)
    local rec = spec and type(spec.levels) == "table" and spec.levels[norm] or nil
    return (rec and type(rec.flags) == "table") and util.deepcopy(rec.flags) or {}
end

--- Delegate compiler-specific ISA flag formatting to active toolchain driver plugin.
function M.isa_compiler_flag(isa, arch)
    local norm = M.normalize_isa(isa, arch)
    if norm == "baseline" then return nil end
    local tc = load_toolchain()
    if tc and type(tc.isa_flag) == "function" then
        return tc.isa_flag(norm, arch)
    end
    return nil
end

local function has_cpu_flag(flagSet, flag, synonyms)
    if flagSet[flag] then return true end
    local syn = synonyms and synonyms[flag]
    if syn and flagSet[syn] then return true end
    return false
end

--- Compute highest microarchitecture level supported by a CPU flag set.
function M.detect_cpu_level(flagSet, arch)
    flagSet = flagSet or {}
    local r = M.rules()
    local synonyms = r.isa_flag_synonyms or {}
    local spec = isa_arch_spec(arch)
    if not spec or type(spec.levels) ~= "table" then
        return "baseline"
    end
    for _, lvl in ipairs(spec.order or {}) do
        local rec = spec.levels[lvl]
        if rec and type(rec.flags) == "table" then
            local okAll = true
            for _, f in ipairs(rec.flags) do
                if not has_cpu_flag(flagSet, f, synonyms) then
                    okAll = false
                    break
                end
            end
            if okAll then return lvl end
        end
    end
    return spec.default_level or "baseline"
end

function M.isa_compatible(reqLevel, reqFlags, hostLevel, hostFlagSet, arch)
    local normReq = M.normalize_isa(reqLevel, arch)
    local normHost = M.normalize_isa(hostLevel, arch)
    local synonyms = M.rules().isa_flag_synonyms or {}

    local needed = {}
    if type(reqFlags) == "table" and #reqFlags > 0 then
        for _, f in ipairs(reqFlags) do needed[#needed + 1] = f end
    elseif normReq ~= "baseline" and normReq ~= "native" then
        needed = M.isa_required_flags(normReq, arch)
    end

    if type(hostFlagSet) == "table" and next(hostFlagSet) ~= nil and #needed > 0 then
        local missing = {}
        for _, f in ipairs(needed) do
            if not has_cpu_flag(hostFlagSet, f, synonyms) then
                missing[#missing + 1] = f
            end
        end
        if #missing > 0 then
            table.sort(missing)
            return false, "missing CPU ISA flags: " .. table.concat(missing, ", ")
        end
        return true, nil
    end

    if normReq == "native" and normHost ~= "native" then
        return false, "artifact compiled for native host ISA without recorded ISA flag set"
    end
    local rReq = M.isa_rank(normReq, arch)
    local rHost = M.isa_rank(normHost, arch)
    if rReq > rHost then
        return false, "requires ISA level " .. normReq .. " > target host " .. normHost
    end
    return true, nil
end

--------------------------------------------------------------------------------
-- 3. Four-Ring Dependency Coupling Taxonomy (100% Data + Plugin Driven)

M.RING = {
    STORE = 0,
    LIBC = 1,
    SYSLIB = 2,
    KERNEL_DRIVER = 3,
}

M.RING_NAMES = {
    [0] = "store-hermetic",
    [1] = "base-libc",
    [2] = "system-hardware-lib",
    [3] = "kernel-driver-proprietary",
}

function M.register_soname_rule(pattern, ring, tag)
    table.insert(customSonameRules, 1, {
        pattern = tostring(pattern),
        ring = tonumber(ring) or 2,
        tag = tostring(tag or "custom"),
    })
end

function M.register_compat_checker(name, fn)
    customCompatCheckers[tostring(name)] = fn
end

function M.classify_soname(soname)
    local s = tostring(soname or "")
    for _, rule in ipairs(customSonameRules) do
        if s:match(rule.pattern) then
            return rule.ring, rule.tag
        end
    end
    for _, rule in ipairs(M.rules().soname_rules or {}) do
        if s:match(rule.pattern) then
            return rule.ring, rule.tag
        end
    end
    return M.RING.STORE, "store-or-lib"
end

function M.stdlib_symbols()
    local out = {}
    for name, spec in pairs(M.rules().stdlib_runtimes or {}) do
        if type(spec) == "table" and type(spec.archive_symbols) == "table" then
            out[name] = spec.archive_symbols
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- 4. Canonical AbiProfile Normalization & Surface-Aware Slot Tagging

local function default_os_field(osName, field)
    osName = tostring(osName or ""):lower()
    local byOs = M.rules().defaults_by_os or {}
    local rec = byOs[osName]
    return rec and rec[field] or nil
end

function M.default_libc_for_os(osName)
    return default_os_field(osName, "libc") or "default"
end

function M.default_cxx_stdlib_for_os(osName)
    return default_os_field(osName, "cxx_stdlib") or "default"
end

--- Parse `libc` shorthand such as `"<flavor>@<version>"` or `"<flavor>"`.
function M.parse_libc(raw, fallbackVer)
    local s = tostring(raw or ""):lower()
    if s == "" then return nil, nil end
    local aliases = M.rules().libc_aliases or {}
    local flavor, ver = s:match("^([%w_%-]+)@([%d%.]+)$")
    if flavor then
        flavor = aliases[flavor] or flavor
        return flavor, ver
    end
    s = aliases[s] or s
    return s, fallbackVer
end

function M.normalize_stdlib(raw, osName)
    local s = tostring(raw or ""):lower()
    if s == "" or s == "default" then
        return M.default_cxx_stdlib_for_os(osName)
    end
    local aliases = M.rules().stdlib_aliases or {}
    if aliases[s] then return aliases[s] end
    local tc = load_toolchain()
    if tc and type(tc.stdlib_aliases) == "function" then
        local drvAliases = tc.stdlib_aliases()
        if drvAliases and drvAliases[s] then return drvAliases[s] end
    end
    return s
end

function M.normalize_surface(raw)
    local s = tostring(raw or ""):lower()
    if s == "c" or s == "c-abi" then return "c" end
    if s == "header" or s == "header-only" then return "header" end
    if s == "tool" or s == "cli" or s == "binary" then return "tool" end
    return "cxx"
end

--- Normalize a port's compiler compatibility policy via registered driver plugins.
function M.normalize_compiler_policy(spec, fspec)
    spec = type(spec) == "table" and spec or {}
    fspec = type(fspec) == "table" and fspec or {}
    local raw = spec.compiler_policy or fspec.compiler_policy
    if raw and tostring(raw) ~= "" then
        local s = tostring(raw):lower():gsub("_", "-")
        if s == "any" then return "any" end
        local stripped = s:gsub("%-only$", "")
        local fam = M.normalize_compiler_family(stripped) or stripped
        if fam and fam ~= "" and fam ~= "any" then
            return fam .. "-only"
        end
        return "any"
    end
    local supp = spec.supported_compilers or fspec.supported_compilers
    if type(supp) == "table" and #supp > 0 then
        local abiGroups, seenGroup = {}, {}
        for _, c in ipairs(supp) do
            local grp = M.compiler_abi_family(c)
            if grp and not seenGroup[grp] then
                seenGroup[grp] = true
                abiGroups[#abiGroups + 1] = grp
            end
        end
        if #abiGroups == 1 then
            return abiGroups[1] .. "-only"
        end
    end
    return "any"
end

--- Normalize compiler family dynamically via registered toolchain driver plugins.
function M.normalize_compiler_family(raw)
    if not raw or tostring(raw) == "" then return nil end
    local tc = load_toolchain()
    if tc and type(tc.normalize_family) == "function" then
        return tc.normalize_family(raw)
    end
    return tostring(raw):lower()
end

--- Map compiler family to its binary/static-archive ABI group via driver plugins.
function M.compiler_abi_family(raw)
    local fam = M.normalize_compiler_family(raw)
    if not fam then return nil end
    local tc = load_toolchain()
    if tc and type(tc.abi_family) == "function" then
        return tc.abi_family(fam)
    end
    return fam
end

function M.normalize_linkage(raw)
    if not raw or tostring(raw) == "" then return nil end
    local s = tostring(raw):lower()
    if s == "shared" or s == "dynamic" or s == "so" or s == "dylib" or s == "dll" then return "shared" end
    if s == "static" or s == "archive" or s == "a" then return "static" end
    if s == "mixed" or s == "both" then return "mixed" end
    if s == "header" or s == "header-only" then return "header" end
    if s == "tool" or s == "cli" or s == "binary" then return "tool" end
    return nil
end

local function default_backend()
    local tc = load_toolchain()
    if tc and type(tc.default_backend) == "function" then
        return tc.default_backend()
    end
    return "default"
end

function M.normalize(raw, hostFacts)
    raw = type(raw) == "table" and raw or {}
    hostFacts = type(hostFacts) == "table" and hostFacts or {}
    local osName = tostring(raw.os or hostFacts.os or gcpkg.sys.os() or ""):lower()
    local arch = tostring(raw.arch or hostFacts.arch or gcpkg.sys.arch() or "x86_64"):lower()

    local libcFlavor, libcVer = M.parse_libc(raw.libc, raw.libc_version)
    if not libcFlavor then
        local hostOs = tostring(hostFacts.os or gcpkg.sys.os() or ""):lower()
        if osName == hostOs and hostFacts.libc then
            libcFlavor = hostFacts.libc
        else
            libcFlavor = M.default_libc_for_os(osName)
        end
    end
    if not libcVer and raw.libc_version and tostring(raw.libc_version) ~= "" then
        libcVer = tostring(raw.libc_version)
    end

    local cxxStdlib = M.normalize_stdlib(raw.cxx_stdlib or raw.stdlib, osName)
    local cxx11Abi = raw.cxx11_abi
    if cxx11Abi == nil then
        cxx11Abi = 1
    else
        cxx11Abi = (cxx11Abi == 0 or cxx11Abi == "0" or cxx11Abi == false) and 0 or 1
    end

    local isa = M.normalize_isa(raw.isa or raw.cpu_isa or raw.microarch, arch)
    local defBackend = default_backend()
    local backend = tostring(raw.backend or defBackend):lower()
    if backend == "" then backend = defBackend end

    -- If libc runtime declares `version_floor: true` and target floor < host libc version,
    -- ask toolchain drivers for a backend capable of targeting older libc floors.
    local libcRt = (M.rules().libc_runtimes or {})[libcFlavor]
    if not raw.backend and libcRt and libcRt.version_floor == true and
       libcVer and hostFacts.libc_version and
       M.cmp_version(libcVer, hostFacts.libc_version) < 0 then
        local tc = load_toolchain()
        if tc and type(tc.select_backend_for_abi) == "function" then
            local selected = tc.select_backend_for_abi(libcFlavor, libcVer, hostFacts.libc_version)
            if selected and selected ~= "" then backend = selected end
        end
    end

    local gpuArch = raw.gpu_arch and tostring(raw.gpu_arch) ~= "" and tostring(raw.gpu_arch) or nil
    local extra = type(raw.extra) == "table" and util.deepcopy(raw.extra) or {}
    local numa = raw.numa
    if numa ~= nil then
        numa = (numa == true or tostring(numa) == "true" or tostring(numa) == "on")
    end

    return {
        os = osName,
        arch = arch,
        libc = libcFlavor,
        libc_version = libcVer,
        cxx_stdlib = cxxStdlib,
        cxx11_abi = cxx11Abi,
        isa = isa,
        gpu_arch = gpuArch,
        numa = numa,
        extra = next(extra) ~= nil and extra or nil,
        backend = backend,
    }
end

function M.is_default(profile, hostFacts)
    hostFacts = hostFacts or {}
    local defOs = tostring(hostFacts.os or gcpkg.sys.os() or ""):lower()
    local defArch = tostring(hostFacts.arch or gcpkg.sys.arch() or "x86_64"):lower()
    local defLibc = hostFacts.libc or M.default_libc_for_os(defOs)
    local defStdlib = M.default_cxx_stdlib_for_os(defOs)
    local defBackend = default_backend()

    if profile.os ~= defOs then return false end
    if profile.arch ~= defArch then return false end
    if profile.libc ~= defLibc then return false end
    if profile.libc_version and profile.libc_version ~= "" then return false end
    if profile.cxx_stdlib ~= defStdlib then return false end
    if (profile.cxx11_abi or 1) ~= 1 then return false end
    if profile.isa and profile.isa ~= "baseline" then return false end
    if profile.gpu_arch and profile.gpu_arch ~= "" then return false end
    if profile.numa ~= nil then return false end
    if type(profile.extra) == "table" and next(profile.extra) ~= nil then return false end
    if profile.backend and profile.backend ~= defBackend then return false end
    return true
end

function M.effective_for_surface(profile, surface, hostFacts)
    surface = M.normalize_surface(surface)
    local p = util.deepcopy(profile)
    if surface == "header" then
        return { surface = "header" }
    elseif surface == "tool" then
        return M.normalize({}, hostFacts)
    elseif surface == "c" then
        p.cxx_stdlib = "c"
        p.cxx11_abi = nil
        return p
    end
    return p
end

function M.short_tag(profile, surface, hostFacts)
    surface = M.normalize_surface(surface)
    if surface == "header" or surface == "tool" then
        return nil
    end
    local eff = M.effective_for_surface(profile, surface, hostFacts)
    hostFacts = hostFacts or {}
    local defOs = tostring(hostFacts.os or gcpkg.sys.os() or ""):lower()
    local defArch = tostring(hostFacts.arch or gcpkg.sys.arch() or "x86_64"):lower()
    local defLibc = hostFacts.libc or M.default_libc_for_os(defOs)
    local defStdlib = M.default_cxx_stdlib_for_os(defOs)
    local defBackend = default_backend()

    local isDef = (eff.os == defOs)
        and (eff.arch == defArch)
        and (eff.libc == defLibc)
        and (not eff.libc_version or eff.libc_version == "")
        and (surface == "c" or (eff.cxx_stdlib == defStdlib and (eff.cxx11_abi or 1) == 1))
        and (not eff.isa or eff.isa == "baseline")
        and (not eff.gpu_arch or eff.gpu_arch == "")
        and (eff.numa == nil)
        and (type(eff.extra) ~= "table" or next(eff.extra) == nil)
        and (not eff.backend or eff.backend == defBackend)
    if isDef then
        return nil
    end

    local stdlibRts = M.rules().stdlib_runtimes or {}
    local parts = {}
    if eff.os ~= defOs or eff.arch ~= defArch then
        parts[#parts + 1] = eff.os .. "_" .. eff.arch
    end
    if eff.libc ~= defLibc or (eff.libc_version and eff.libc_version ~= "") then
        local lt = eff.libc
        if eff.libc_version and eff.libc_version ~= "" then
            lt = lt .. eff.libc_version:gsub("%.", "_")
        end
        parts[#parts + 1] = lt
    end
    if surface ~= "c" then
        local rt = stdlibRts[eff.cxx_stdlib]
        if eff.cxx_stdlib ~= defStdlib then
            if rt and rt.short_tag then
                parts[#parts + 1] = tostring(rt.short_tag)
            else
                parts[#parts + 1] = tostring(eff.cxx_stdlib):gsub("%+", "x")
            end
        end
        if eff.cxx11_abi == 0 then
            parts[#parts + 1] = (rt and rt.cxx03_tag) or "cxxabi0"
        end
    end
    if eff.isa and eff.isa ~= "baseline" then
        parts[#parts + 1] = eff.isa:gsub("[^%w]+", "")
    end
    if eff.gpu_arch and eff.gpu_arch ~= "" then
        parts[#parts + 1] = "gpu_" .. eff.gpu_arch:gsub("[^%w]+", "")
    end
    if eff.numa == true then
        parts[#parts + 1] = "numa"
    elseif eff.numa == false then
        parts[#parts + 1] = "nonuma"
    end
    if type(eff.extra) == "table" then
        for _, k in ipairs(util.keys(eff.extra)) do
            parts[#parts + 1] = tostring(k):gsub("[^%w]+", "") .. "_" .. tostring(eff.extra[k]):gsub("[^%w]+", "")
        end
    end
    if eff.backend and eff.backend ~= defBackend then
        parts[#parts + 1] = eff.backend
    end
    return #parts > 0 and table.concat(parts, "-") or nil
end

function M.fingerprint(profile, surface, hostFacts)
    local eff = M.effective_for_surface(profile, surface, hostFacts)
    if eff.surface == "header" then return "abi=header" end
    local parts = {
        "os=" .. tostring(eff.os or ""),
        "arch=" .. tostring(eff.arch or ""),
        "libc=" .. tostring(eff.libc or "") .. (eff.libc_version and ("@" .. eff.libc_version) or ""),
        "stdlib=" .. tostring(eff.cxx_stdlib or "c"),
        "cxx11=" .. tostring(eff.cxx11_abi == nil and "na" or eff.cxx11_abi),
        "isa=" .. tostring(eff.isa or "baseline"),
        "gpu=" .. tostring(eff.gpu_arch or ""),
        "numa=" .. tostring(eff.numa == nil and "auto" or tostring(eff.numa)),
        "backend=" .. tostring(eff.backend or default_backend()),
    }
    if type(eff.extra) == "table" then
        for _, k in ipairs(util.keys(eff.extra)) do
            parts[#parts + 1] = tostring(k) .. "=" .. tostring(eff.extra[k])
        end
    end
    return table.concat(parts, "|")
end

--------------------------------------------------------------------------------
-- 5. Four-Tier Compatibility-Driven Migration Decision Engine

function M.compare(manifest, targetHost, opts)
    opts = opts or {}
    targetHost = targetHost or {}
    local reasons = {}
    local warnings = {}

    local scope = manifest.scope or "store"
    local oldRel = manifest.relocation or {}
    local audit = manifest.binary_audit or manifest.elf_audit or {}
    local artAbi = manifest.abi or {}
    local surface = M.normalize_surface(manifest.abi_surface)
    local ring = tonumber(manifest.compat_ring) or tonumber(audit.highest_ring) or 0
    local driverBinding = manifest.driver_binding or "hard"

    local function fail(code, detail)
        reasons[#reasons + 1] = { code = code, detail = detail, message = detail }
    end
    local function warn(code, detail)
        warnings[#warnings + 1] = { code = code, detail = detail, message = detail }
    end

    if scope == "system" or oldRel.strategy == "reinstall" then
        fail("E_SYSTEM_SCOPE", "port has system scope / host-bound SDK effects")
    end

    local isBinary = (tonumber(audit.binary_count) or tonumber(audit.elf_count) or tonumber(oldRel.binary_count) or tonumber(oldRel.elf_count) or 0) > 0
        or (type(manifest.libs) == "table" and #manifest.libs > 0)
        or (type(manifest.binaries) == "table" and #manifest.binaries > 0)

    if surface ~= "header" and isBinary and next(targetHost) ~= nil then
        -- Pure microkernel comparison dispatch: every concrete ABI axis
        -- (OS/arch, libc, C++ stdlib, ISA, page size, hardware libs, drivers)
        -- is evaluated by registered ABI/probe plugins (`core-ports/platforms/<os>/probe.lua`,
        -- `core-ports/system-lib/*/probe.lua`, `ports/*/probe.lua`).
        local helpers = {
            abi = M,
            surface = surface,
            ring = ring,
            driver_binding = driverBinding,
            fail = fail,
            warn = warn,
        }
        local ring3Handled = false
        for _, name in ipairs(util.keys(customCompatCheckers)) do
            local ok, handled = pcall(customCompatCheckers[name], manifest, targetHost, opts, helpers)
            if ok and handled == true then ring3Handled = true end
        end
        local okHf, hfMod = pcall(require, "gcpkg.host_facts")
        if okHf and hfMod and type(hfMod.port_probes) == "function" then
            for _, plugin in ipairs(hfMod.port_probes()) do
                if type(plugin.abi_compare) == "function" then
                    local ok, handled = pcall(plugin.abi_compare, manifest, targetHost, opts, helpers)
                    if ok and handled == true then ring3Handled = true end
                end
            end
        end
        if ring >= M.RING.KERNEL_DRIVER and driverBinding ~= "dlopen-stub" and not ring3Handled then
            if not opts.allow_ring3_relocate then
                fail("E_DRIVER_ABI_MISMATCH",
                     "Ring-3 kernel/driver-coupled binary requires target-side verification or rebuild")
            end
        end
    end

    if #reasons > 0 then
        return {
            decision = (scope == "system" or oldRel.strategy == "reinstall") and "reinstall" or "rebuild",
            compatible = false,
            ring = ring,
            reasons = reasons,
            diagnostics = reasons,
            warnings = warnings,
            needs_binary_relocate = false,
            needs_prefix_rewrite = false,
        }
    end

    local oldStore = opts.old_store or ""
    local newStore = opts.new_store or oldStore
    local storeMoved = (oldStore ~= "" and newStore ~= "" and oldStore ~= newStore)

    local needsBinaryReloc = false
    if audit.has_old_store_rpath and storeMoved then
        needsBinaryReloc = true
    elseif storeMoved and type(audit.rpaths) == "table" then
        for _, rp in ipairs(audit.rpaths) do
            if tostring(rp):find(oldStore, 1, true) then
                needsBinaryReloc = true
                break
            end
        end
    end
    if not needsBinaryReloc and targetHost.interp and type(audit.interps) == "table" then
        for _, interp in ipairs(audit.interps) do
            if interp ~= "" and interp ~= targetHost.interp then
                needsBinaryReloc = true
                break
            end
        end
    end
    if next(audit) == nil and oldRel.needs_binary_relocate and storeMoved then
        needsBinaryReloc = true
    end

    local needsPrefixRewrite = (oldRel.needs_prefix_rewrite == true) and storeMoved
    local decision = "reuse-direct"
    if needsBinaryReloc then
        decision = "binary-relocate"
    elseif needsPrefixRewrite then
        decision = "rewrite-prefix"
    end

    return {
        decision = decision,
        compatible = true,
        ring = ring,
        reasons = reasons,
        diagnostics = reasons,
        warnings = warnings,
        needs_binary_relocate = needsBinaryReloc,
        needs_prefix_rewrite = needsPrefixRewrite,
    }
end

M.compare_host = M.compare

return M
