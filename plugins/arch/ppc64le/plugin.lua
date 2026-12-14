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
        local defaultLvl = facts.default_isa or facts.default_level or "power8"

        local function isa_rank(lvl)
            local k = tostring(lvl or defaultLvl):lower()
            if ranks[k] ~= nil then return tonumber(ranks[k]) end
            if k == "native" then return 99 end
            return nil
        end

        local function isa_compatible(reqLvl, _, hostLvl)
            local rl = tostring(reqLvl or defaultLvl):lower()
            local hl = tostring(hostLvl or defaultLvl):lower()
            if rl == "native" and hl ~= "native" then
                return false, "ppc64le artifact built with -mcpu=native is not portable to host " .. hl
            end
            local rr, hr = isa_rank(rl), isa_rank(hl)
            if not rr then
                if rl ~= hl then
                    return false, "ppc64le artifact requires unrecognized ISA level '" .. rl .. "'"
                end
            elseif not hr or rr > hr then
                return false, string.format("ppc64le artifact requires %s > host %s", rl, hl)
            end
            return true, nil
        end

        local function compiler_flags(isa)
            local cpu = (not isa or isa == "" or isa == "baseline") and defaultLvl or tostring(isa)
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

        local function identity_part(f)
            local cpu = tostring((f and f.isa) or defaultLvl):lower()
            return "ppc64le-elfv2-" .. cpu
        end

        local axis = {
            name = "arch",
            priority = 20,
            identity_part = identity_part,
            slot_key_part = identity_part,
            runtime_requirement = function(f)
                return {
                    arch = "ppc64le",
                    bits = 64,
                    endian = "little",
                    abi = "elfv2",
                    isa = tostring((f and f.isa) or defaultLvl):lower(),
                }
            end,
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
            inspect_artifact = function(sc, prefix)
                local svcs = (sc and sc.services_in and sc:services_in("binfmt")) or {}
                if #svcs == 0 then
                    local bf = sc and sc.service and sc:service("binfmt") or nil
                    if bf then svcs = { { impl = bf } } end
                end
                if #svcs == 0 then return nil end
                local arches, endians, abis, totalBins = {}, {}, {}, 0
                for _, item in ipairs(svcs) do
                    local bf = item and item.impl
                    if bf and type(bf.scan_prefix) == "function" then
                        for _, b in ipairs(bf.scan_prefix(prefix) or {}) do
                            totalBins = totalBins + 1
                            if b.arch then arches[#arches + 1] = b.arch end
                            if b.endian then endians[#endians + 1] = b.endian end
                            if b.abi then abis[#abis + 1] = b.abi end
                        end
                    end
                end
                return {
                    arch = "ppc64le",
                    bits = 64,
                    endian = "little",
                    abi = "elfv2",
                    observed_arches = util.uniq(arches),
                    observed_endians = util.uniq(endians),
                    observed_abis = util.uniq(abis),
                    binary_count = totalBins,
                }
            end,
            satisfies_declared = function(obs)
                local diags = {}
                if type(obs) ~= "table" then return diags end
                for _, a in ipairs(obs.observed_arches or {}) do
                    if a ~= "ppc64le" then
                        diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "observed binary arch='" .. tostring(a) .. "' inside ppc64le slot" }
                    end
                end
                for _, e in ipairs(obs.observed_endians or {}) do
                    if e ~= "little" then
                        diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "observed endian='" .. tostring(e) .. "' inside little-endian ppc64le slot" }
                    end
                end
                for _, ab in ipairs(obs.observed_abis or {}) do
                    if ab ~= "elfv2" then
                        diags[#diags + 1] = { code = "E_PPC_ABI_MISMATCH", message = "observed ABI '" .. ab .. "' inside ppc64le (elfv2) slot" }
                    end
                end
                return diags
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
            compare_graph = function(nodes)
                local diags, seenArch = {}, nil
                for _, n in ipairs(nodes or {}) do
                    local a = n and n.abi and n.abi.axes and n.abi.axes.arch
                    if type(a) == "table" then
                        if a.arch then
                            if seenArch and seenArch ~= a.arch then
                                diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "mixed architectures in link closure: " .. seenArch .. " vs " .. a.arch }
                            end
                            seenArch = a.arch
                        end
                        if a.abi and a.abi ~= "elfv2" then
                            diags[#diags + 1] = { code = "E_PPC_ABI_MISMATCH", message = "non-elfv2 node in ppc64le link closure: " .. tostring(a.abi) }
                        end
                    end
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
