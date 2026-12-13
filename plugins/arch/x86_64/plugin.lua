-- x86_64 CPU Architecture Factor Plugin (Boundaries #64, #66, #68, #76).
-- Probes x86-64 psABI microarchitecture levels (v1/v2/v3/v4) from `/proc/cpuinfo`
-- flags and validates artifact ISA & explicit SIMD flag compatibility.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function read_x86_flags(fs)
    local flags = {}
    if not fs.isfile("/proc/cpuinfo") then return flags end
    local txt = fs.read("/proc/cpuinfo") or ""
    local line = txt:match("flags%s*:%s*([^\r\n]+)")
    if line then
        for tok in line:gmatch("%S+") do
            flags[tok:lower()] = true
        end
    end
    return flags
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local ranks = facts.isa_ranks or {}
        local levelFlags = facts.level_flags or {}

        local function detect_level(flags)
            for _, lvl in ipairs(facts.detect_order or {}) do
                local req = levelFlags[lvl] or {}
                local ok = (#req > 0)
                for _, f in ipairs(req) do
                    if not flags[f] then ok = false; break end
                end
                if ok then return lvl end
            end
            return facts.default_level or "x86-64-v1"
        end

        local function isa_rank(lvl)
            local k = tostring(lvl or facts.default_level or "x86-64-v1"):lower()
            return tonumber(ranks[k]) or (k == "native" and 99 or 1)
        end

        local function isa_compatible(reqLvl, reqFlags, hostLvl, hostFlags)
            local rl = tostring(reqLvl or facts.default_level or "x86-64-v1"):lower()
            local hl = tostring(hostLvl or facts.default_level or "x86-64-v1"):lower()
            if rl == "native" and hl ~= "native" then
                return false, "x86_64 artifact built with -march=native is not portable to host " .. hl
            end
            local rr, hr = isa_rank(rl), isa_rank(hl)
            if rr > hr then
                return false, string.format("x86_64 artifact requires ISA %s (rank %d) > host %s (rank %d)", rl, rr, hl, hr)
            end
            if type(reqFlags) == "table" and type(hostFlags) == "table" then
                for _, f in ipairs(reqFlags) do
                    if not hostFlags[tostring(f):lower()] then
                        return false, "x86_64 host CPU missing required flag '" .. tostring(f) .. "'"
                    end
                end
            end
            return true, nil
        end

        local function compiler_flags(isa)
            if not isa or isa == "" or isa == "baseline" or isa == "x86-64-v1" then
                return { "-march=x86-64" }
            end
            return { "-march=" .. tostring(isa) }
        end

        local function verify_macros(macros)
            if not (macros["__x86_64__"] or macros["_M_X64"]) then
                return false, "x86_64 target requires __x86_64__ or _M_X64 macro"
            end
            return true
        end

        local axis = {
            name = "arch",
            priority = 20,
            probe_host = function(_, opts)
                opts = opts or {}
                local flags = read_x86_flags(fs)
                local lvl = opts.isa or detect_level(flags)
                local hl = {}
                for _, f in ipairs(facts.highlights or {}) do
                    if flags[f] then hl[#hl + 1] = f end
                end
                return {
                    arch = "x86_64",
                    family = "x86",
                    bits = 64,
                    endian = "little",
                    abi = "sysv64",
                    isa = lvl,
                    cpu_flags = flags,
                    cpu_highlights = hl,
                }
            end,
            slot_key_part = function(f)
                local lvl = tostring((f and f.isa) or facts.default_level or "x86-64-v1"):lower()
                if lvl == "baseline" or lvl == "x86-64" or lvl == "x86-64-v1" then
                    return "x86_64"
                end
                return "x86_64-" .. lvl
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.arch and host.arch and art.arch ~= host.arch then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "artifact arch=" .. tostring(art.arch) .. " != host x86_64" }
                end
                local ok, err = isa_compatible(art.isa, art.cpu_flags, host.isa, host.cpu_flags)
                if not ok then
                    diags[#diags + 1] = { code = "E_ISA_INCOMPATIBLE", message = err }
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            detect_level = detect_level,
            isa_rank = isa_rank,
            isa_compatible = isa_compatible,
            compiler_flags = compiler_flags,
            verify_macros = verify_macros,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { arch = { x86_64 = { name = "x86_64", impl = api, priority = 20 } } },
        }
    end,
}
