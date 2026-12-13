-- LoongArch64 (lp64d) CPU Architecture Factor Plugin (Boundaries #64, #66, #68, #78).
-- Parses `/proc/cpuinfo` `Features` for `lsx` (128-bit) and `lasx` (256-bit) SIMD extensions.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function read_loongarch_features(fs)
    local flags = {}
    if not fs.isfile("/proc/cpuinfo") then return flags end
    local txt = fs.read("/proc/cpuinfo") or ""
    local line = txt:match("Features%s*:%s*([^\r\n]+)")
    if line then
        for tok in line:gmatch("%S+") do flags[tok:lower()] = true end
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
            return facts.default_level or "la464"
        end

        local function isa_rank(lvl)
            local k = tostring(lvl or "la464"):lower()
            return tonumber(ranks[k]) or (k == "native" and 99 or 1)
        end

        local function isa_compatible(reqLvl, reqFlags, hostLvl, hostFlags)
            local rl = tostring(reqLvl or "la464"):lower()
            local hl = tostring(hostLvl or "la464"):lower()
            if rl == "native" and hl ~= "native" then
                return false, "loongarch64 artifact built with -march=native is not portable to host " .. hl
            end
            if isa_rank(rl) > isa_rank(hl) then
                return false, string.format("loongarch64 artifact requires %s > host %s", rl, hl)
            end
            if type(reqFlags) == "table" and type(hostFlags) == "table" then
                for _, f in ipairs(reqFlags) do
                    if not hostFlags[tostring(f):lower()] then
                        return false, "loongarch64 host CPU missing extension '" .. tostring(f) .. "'"
                    end
                end
            end
            return true, nil
        end

        local function compiler_flags(isa)
            local march = (not isa or isa == "" or isa == "baseline") and "la464" or tostring(isa)
            return { "-march=" .. march, "-mabi=lp64d" }
        end

        local function verify_macros(macros)
            if not macros["__loongarch64"] then
                return false, "loongarch64 target requires __loongarch64 macro"
            end
            return true
        end

        local axis = {
            name = "arch",
            priority = 20,
            probe_host = function(_, opts)
                opts = opts or {}
                local flags = read_loongarch_features(fs)
                return {
                    arch = "loongarch64",
                    family = "loongarch",
                    bits = 64,
                    endian = "little",
                    abi = "lp64d",
                    isa = opts.isa or detect_level(flags),
                    cpu_flags = flags,
                }
            end,
            slot_key_part = function(f)
                return "loongarch64-" .. tostring((f and f.isa) or "la464"):lower()
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.arch and host.arch and art.arch ~= host.arch then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "artifact arch=" .. tostring(art.arch) .. " != host loongarch64" }
                end
                local ok, err = isa_compatible(art.isa, art.cpu_flags, host.isa, host.cpu_flags)
                if not ok then diags[#diags + 1] = { code = "E_ISA_INCOMPATIBLE", message = err } end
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
            services = { arch = { loongarch64 = { name = "loongarch64", impl = api, priority = 20 } } },
        }
    end,
}
