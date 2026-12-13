-- gcpkg.cxx_abi_rules -- Pure behavior over declarative `rules.yaml` owned by
-- `core-ports/plugins/c-toolchain/` (ZERO hardcoded rule tables in Lua).
local abi = require("gcpkg.abi")
local yaml = require("gcpkg.yaml")
local util = require("gcpkg.util")

local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local M = { _rulesCache = nil }

M.RING = {
    PURE = 0,
    LIBC = 1,
    BASE_RUNTIME = 1,
    SYSTEM_EXT = 2,
    KERNEL_DRIVER = 3,
}

function M.rules()
    if M._rulesCache then return M._rulesCache end
    local path = util.join(PORT_DIR, "rules.yaml")
    local doc = yaml.parse_file(path)
    assert(type(doc) == "table", "cxx_abi_rules: failed to parse " .. tostring(path))
    M._rulesCache = doc
    return doc
end

function M.reset()
    M._rulesCache = nil
end

function M.default_libc_for_os(osName)
    local d = (M.rules().defaults_by_os or {})[tostring(osName or ""):lower()]
    return (d and d.libc) or "glibc"
end

function M.default_cxx_stdlib_for_os(osName)
    local d = (M.rules().defaults_by_os or {})[tostring(osName or ""):lower()]
    return (d and d.cxx_stdlib) or "libstdc++"
end

function M.classify_soname(soname)
    local s = tostring(soname or "")
    for _, rule in ipairs(M.rules().soname_rings or {}) do
        if s:match(rule.pattern) then
            return tonumber(rule.ring) or 0, tostring(rule.tag or "store")
        end
    end
    return M.RING.PURE, "store"
end

function M.stdlib_symbols()
    local out = {}
    for name, rt in pairs(M.rules().stdlib_runtimes or {}) do
        if type(rt) == "table" and type(rt.archive_symbols) == "table" then
            out[name] = rt.archive_symbols
        end
    end
    return out
end

local function norm_arch(arch)
    local a = tostring(arch or ""):lower()
    if a == "amd64" then return "x86_64" end
    if a == "arm64" then return "aarch64" end
    return a
end

function M.isa_rank(level, arch)
    local spec = (M.rules().isa_arches or {})[norm_arch(arch)]
    local l = tostring(level or "baseline"):lower()
    if spec and spec.ranks and spec.ranks[l] then
        return tonumber(spec.ranks[l]) or 1
    end
    return l == "native" and 99 or 1
end

function M.detect_cpu_level(flags, arch)
    local spec = (M.rules().isa_arches or {})[norm_arch(arch)]
    if not spec then return "baseline" end
    flags = flags or {}
    for _, lvl in ipairs(spec.detect_order or {}) do
        local req = (spec.level_flags or {})[lvl] or {}
        local ok = (#req > 0)
        for _, f in ipairs(req) do
            if not flags[f] then ok = false; break end
        end
        if ok then return lvl end
    end
    return spec.default_level or "baseline"
end

function M.isa_compatible(reqLevel, reqFlags, hostLevel, hostFlags, arch)
    local r = M.isa_rank(reqLevel, arch)
    local h = M.isa_rank(hostLevel, arch)
    if tostring(reqLevel or ""):lower() == "native" and tostring(hostLevel or ""):lower() ~= "native" then
        return false, "artifact compiled with isa=native cannot be assumed portable to host " .. tostring(hostLevel)
    end
    if r > h then
        return false, string.format("artifact requires ISA %s (rank %d) > target host %s (rank %d)",
            tostring(reqLevel), r, tostring(hostLevel), h)
    end
    if type(reqFlags) == "table" and type(hostFlags) == "table" then
        for _, f in ipairs(reqFlags) do
            if not hostFlags[tostring(f):lower()] then
                return false, "target CPU missing required ISA flag '" .. tostring(f) .. "'"
            end
        end
    end
    return true, nil
end

function M.compiler_abi_family(raw)
    if not raw or raw == "" then return nil end
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    if okTc and tc and type(tc.abi_family) == "function" then
        local fam = tc.abi_family(raw)
        if fam and fam ~= "" then return fam end
    end
    return tostring(raw):lower()
end

function M.normalize_linkage(raw)
    if not raw or raw == "" then return nil end
    local s = tostring(raw):lower()
    if s == "shared" or s == "dynamic" then return "shared" end
    if s == "static" then return "static" end
    if s == "both" or s == "mixed" then return "mixed" end
    return s
end

function M.normalize_compiler_policy(spec, fspec)
    local raw = (type(spec) == "table" and spec.compiler_policy)
        or (type(fspec) == "table" and fspec.compiler_policy)
    if type(raw) == "string" and raw ~= "" then return raw:lower() end
    local supp = (type(spec) == "table" and spec.supported_compilers)
        or (type(fspec) == "table" and fspec.supported_compilers)
    if type(supp) == "table" and #supp == 1 then
        return tostring(supp[1]):lower() .. "-only"
    end
    return "any"
end

function M.effective_for_surface(profile, surface)
    local p = util.deepcopy(profile or {})
    surface = abi.normalize_surface(surface)
    if surface == "header" or surface == "tool" then
        return { schema = 1, os = p.os, arch = p.arch }
    end
    if surface == "c" then
        p.cxx_stdlib = nil
        p.cxx11_abi = nil
    end
    return p
end

function M.short_tag(profile, surface, hostFacts)
    return abi.slot_tag(profile, surface, { host = hostFacts })
end

return M
