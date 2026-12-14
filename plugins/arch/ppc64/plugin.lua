-- PowerPC64 Big-Endian CPU Architecture Factor Plugin (Boundaries #64, #65, #68).
-- Strictly distinguishes Big-Endian `ppc64` (`__BIG_ENDIAN__`, ELFv1 or FreeBSD ELFv2)
-- from Little-Endian `ppc64le` (`elfv2`).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function detect_ppc64_gen(fs)
    if not fs.isfile("/proc/cpuinfo") then return "ppc64" end
    local txt = (fs.read("/proc/cpuinfo") or ""):lower()
    if txt:find("power10", 1, true) then return "power10" end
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
        local defaultLvl = facts.default_isa or facts.default_level or "ppc64"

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
                return false, "ppc64 artifact built with -mcpu=native is not portable to host " .. hl
            end
            local rr, hr = isa_rank(rl), isa_rank(hl)
            if not rr then
                if rl ~= hl then
                    return false, "ppc64 artifact requires unrecognized ISA level '" .. rl .. "'"
                end
            elseif not hr or rr > hr then
                return false, string.format("ppc64 artifact requires %s > host %s", rl, hl)
            end
            return true, nil
        end

        local function compiler_flags(isa, opts)
            local abiFlag = (opts and opts.abi == "elfv2") and "-mabi=elfv2" or "-mabi=elfv1"
            local cpu = (not isa or isa == "" or isa == "baseline") and defaultLvl or tostring(isa)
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

        local function identity_part(f)
            local abiName = tostring((f and f.abi) or facts.abi or "elfv1"):lower()
            local cpu = tostring((f and f.isa) or defaultLvl):lower()
            return "ppc64-" .. abiName .. "-" .. cpu
        end

        local axis = {
            name = "arch",
            priority = 20,
            identity_part = identity_part,
            slot_key_part = identity_part,
            runtime_requirement = function(f)
                return {
                    arch = "ppc64",
                    bits = 64,
                    endian = "big",
                    abi = tostring((f and f.abi) or facts.abi or "elfv1"):lower(),
                    isa = tostring((f and f.isa) or defaultLvl):lower(),
                }
            end,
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
                    arch = "ppc64",
                    bits = 64,
                    endian = "big",
                    observed_arches = util.uniq(arches),
                    observed_endians = util.uniq(endians),
                    observed_abis = util.uniq(abis),
                    binary_count = totalBins,
                }
            end,
            satisfies_declared = function(obs, decl)
                local diags = {}
                if type(obs) ~= "table" then return diags end
                for _, a in ipairs(obs.observed_arches or {}) do
                    if a ~= "ppc64" then
                        diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "observed binary arch='" .. tostring(a) .. "' inside ppc64 slot" }
                    end
                end
                for _, e in ipairs(obs.observed_endians or {}) do
                    if e ~= "big" then
                        diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "observed endian='" .. tostring(e) .. "' inside big-endian ppc64 slot" }
                    end
                end
                if type(decl) == "string" then
                    local declAbi = decl:match("^ppc64%-(elfv[12])%-")
                    if declAbi then
                        for _, ab in ipairs(obs.observed_abis or {}) do
                            if ab ~= declAbi then
                                diags[#diags + 1] = { code = "E_PPC_ABI_MISMATCH", message = "observed ABI '" .. ab .. "' != declared '" .. declAbi .. "'" }
                            end
                        end
                    end
                end
                return diags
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
            compare_graph = function(nodes)
                local diags, seenArch, seenAbi = {}, nil, nil
                for _, n in ipairs(nodes or {}) do
                    local a = n and n.abi and n.abi.axes and n.abi.axes.arch
                    if type(a) == "table" then
                        if a.arch then
                            if seenArch and seenArch ~= a.arch then
                                diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "mixed architectures in link closure: " .. seenArch .. " vs " .. a.arch }
                            end
                            seenArch = a.arch
                        end
                        if a.abi then
                            if seenAbi and seenAbi ~= a.abi then
                                diags[#diags + 1] = { code = "E_PPC_ABI_MISMATCH", message = "mixed ppc64 ABIs in link closure: " .. seenAbi .. " vs " .. a.abi }
                            end
                            seenAbi = a.abi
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
            services = { arch = { ppc64 = { name = "ppc64", impl = api, priority = 20 } } },
        }
    end,
}
