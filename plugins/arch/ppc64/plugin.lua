-- PowerPC64 Big-Endian CPU Architecture Factor Plugin (Boundaries #64, #65, #68).
-- Strictly distinguishes Big-Endian `ppc64` (`__BIG_ENDIAN__`, ELFv1 or FreeBSD ELFv2)
-- from Little-Endian `ppc64le` (`elfv2`).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function detect_ppc64_gen(fs)
    if not fs.isfile("/proc/cpuinfo") then return "ppc64" end
    local txt = (fs.read("/proc/cpuinfo") or ""):lower()
    if txt:find("power9", 1, true) then return "power9" end
    if txt:find("power8", 1, true) then return "power8" end
    if txt:find("power7", 1, true) then return "power7" end
    return "ppc64"
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local ranks = facts.isa_ranks or {}

        local function isa_rank(lvl)
            local k = tostring(lvl or "ppc64"):lower()
            return tonumber(ranks[k]) or (k == "native" and 99 or 1)
        end

        local function isa_compatible(reqLvl, _, hostLvl)
            local rl = tostring(reqLvl or "ppc64"):lower()
            local hl = tostring(hostLvl or "ppc64"):lower()
            if rl == "native" and hl ~= "native" then
                return false, "ppc64 artifact built with -mcpu=native is not portable to host " .. hl
            end
            if isa_rank(rl) > isa_rank(hl) then
                return false, string.format("ppc64 artifact requires %s > host %s", rl, hl)
            end
            return true, nil
        end

        local function compiler_flags(isa, opts)
            local abiFlag = (opts and opts.abi == "elfv2") and "-mabi=elfv2" or "-mabi=elfv1"
            local cpu = (not isa or isa == "" or isa == "baseline") and "ppc64" or tostring(isa)
            return { abiFlag, "-mbig-endian", "-mcpu=" .. cpu }
        end

        local function verify_macros(macros)
            if not macros["__powerpc64__"] then
                return false, "ppc64 target requires __powerpc64__ macro"
            end
            local isBE = macros["__BIG_ENDIAN__"] ~= nil
                or (macros["__BYTE_ORDER__"] ~= nil and macros["__BYTE_ORDER__"] == macros["__ORDER_BIG_ENDIAN__"])
            if not isBE then
                return false, "ppc64 target requires big-endian compiler (got little-endian or unknown)"
            end
            return true
        end

        local axis = {
            name = "arch",
            priority = 20,
            probe_host = function(_, opts)
                opts = opts or {}
                return {
                    arch = "ppc64",
                    family = "powerpc",
                    bits = 64,
                    endian = "big",
                    abi = opts.abi or facts.abi or "elfv1",
                    isa = opts.isa or detect_ppc64_gen(fs),
                }
            end,
            slot_key_part = function(f)
                local abiName = tostring((f and f.abi) or facts.abi or "elfv1")
                local cpu = tostring((f and f.isa) or "ppc64"):lower()
                return "ppc64-" .. abiName .. "-" .. cpu
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.arch and host.arch and art.arch ~= host.arch then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "artifact arch=" .. tostring(art.arch) .. " != host ppc64" }
                end
                if art.abi and host.abi and art.abi ~= host.abi then
                    diags[#diags + 1] = { code = "E_PPC_ABI_MISMATCH", message = "ppc64 ABI mismatch: artifact=" .. tostring(art.abi) .. " != host " .. tostring(host.abi) }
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
            services = { arch = { ppc64 = { name = "ppc64", impl = api, priority = 20 } } },
        }
    end,
}
