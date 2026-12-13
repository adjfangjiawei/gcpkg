-- PowerPC64 Little-Endian (ELFv2) CPU Architecture Factor Plugin (Boundaries #64, #65, #68, #78).
-- Enforces ELFv2 ABI (`_CALL_ELF == 2`) + Little-Endian (`__LITTLE_ENDIAN__`),
-- probes POWER8/POWER9/POWER10 generation from `/proc/cpuinfo` `cpu : POWER...`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function detect_power_gen(fs)
    if not fs.isfile("/proc/cpuinfo") then return "power8" end
    local txt = (fs.read("/proc/cpuinfo") or ""):lower()
    if txt:find("power10", 1, true) then return "power10" end
    if txt:find("power9", 1, true) then return "power9" end
    return "power8"
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local ranks = facts.isa_ranks or {}

        local function isa_rank(lvl)
            local k = tostring(lvl or "power8"):lower()
            return tonumber(ranks[k]) or (k == "native" and 99 or 1)
        end

        local function isa_compatible(reqLvl, _, hostLvl)
            local rl = tostring(reqLvl or "power8"):lower()
            local hl = tostring(hostLvl or "power8"):lower()
            if rl == "native" and hl ~= "native" then
                return false, "ppc64le artifact built with -mcpu=native is not portable to host " .. hl
            end
            if isa_rank(rl) > isa_rank(hl) then
                return false, string.format("ppc64le artifact requires %s > host %s", rl, hl)
            end
            return true, nil
        end

        local function compiler_flags(isa)
            local cpu = (not isa or isa == "" or isa == "baseline") and "power8" or tostring(isa)
            return { "-mabi=elfv2", "-mlittle-endian", "-mcpu=" .. cpu }
        end

        local function verify_macros(macros)
            if not macros["__powerpc64__"] then
                return false, "ppc64le target requires __powerpc64__ macro"
            end
            local isLE = macros["__LITTLE_ENDIAN__"] ~= nil
                or (macros["__BYTE_ORDER__"] ~= nil and macros["__BYTE_ORDER__"] == macros["__ORDER_LITTLE_ENDIAN__"])
            if not isLE then
                return false, "ppc64le target requires little-endian compiler (got big-endian or unknown)"
            end
            if macros["_CALL_ELF"] and tostring(macros["_CALL_ELF"]) ~= "2" then
                return false, "ppc64le requires ELFv2 ABI (_CALL_ELF=2, got " .. tostring(macros["_CALL_ELF"]) .. ")"
            end
            return true
        end

        local axis = {
            name = "arch",
            priority = 20,
            probe_host = function(_, opts)
                opts = opts or {}
                return {
                    arch = "ppc64le",
                    family = "powerpc",
                    bits = 64,
                    endian = "little",
                    abi = "elfv2",
                    isa = opts.isa or detect_power_gen(fs),
                }
            end,
            slot_key_part = function(f)
                local cpu = tostring((f and f.isa) or "power8"):lower()
                return "ppc64le-elfv2-" .. cpu
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.arch and host.arch and art.arch ~= host.arch then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "artifact arch=" .. tostring(art.arch) .. " != host ppc64le" }
                end
                if art.abi and art.abi ~= "elfv2" then
                    diags[#diags + 1] = { code = "E_PPC_ABI_MISMATCH", message = "ppc64le requires elfv2 (artifact has " .. tostring(art.abi) .. ")" }
                end
                local ok, err = isa_compatible(art.isa, nil, host.isa)
                if not ok then
                    diags[#diags + 1] = { code = "E_ISA_INCOMPATIBLE", message = err }
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            isa_rank = isa_rank,
            isa_compatible = isa_compatible,
            compiler_flags = compiler_flags,
            verify_macros = verify_macros,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { arch = { ppc64le = { name = "ppc64le", impl = api, priority = 20 } } },
        }
    end,
}
