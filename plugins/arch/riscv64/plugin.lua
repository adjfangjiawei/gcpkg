-- RISC-V 64-bit (lp64d) CPU Architecture Factor Plugin (Boundaries #64, #66, #68, #76).
-- Parses Linux `/proc/cpuinfo` `isa : rv64imafdc_zba_zbb_...` extension string
-- to determine RVA20/RVA22/RVA23 profile support and Vector (`v`) extension presence.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function parse_riscv_isa(fs)
    local exts = {}
    if not fs.isfile("/proc/cpuinfo") then return "rv64gc", exts end
    local txt = fs.read("/proc/cpuinfo") or ""
    local isaStr = txt:match("isa%s*:%s*([^\r\n]+)")
    if not isaStr then return "rv64gc", exts end
    isaStr = util.trim(isaStr):lower()
    local baseLetters = isaStr:match("^rv64([a-z]+)") or ""
    for i = 1, #baseLetters do
        exts[baseLetters:sub(i, i)] = true
    end
    for ext in isaStr:gmatch("_([a-z0-9]+)") do
        exts[ext] = true
    end
    if exts["v"] and exts["zba"] and exts["zbb"] and exts["zbs"] then
        return "rva23u64", exts
    elseif exts["zba"] and exts["zbb"] and exts["zbs"] then
        return "rva22u64", exts
    elseif exts["i"] and exts["m"] and exts["a"] and exts["f"] and exts["d"] and exts["c"] then
        return "rva20u64", exts
    end
    return "rv64gc", exts
end

local function iter_flag_list(tbl)
    local out = {}
    if type(tbl) ~= "table" then return out end
    if #tbl > 0 then
        for _, f in ipairs(tbl) do out[#out + 1] = tostring(f):lower() end
    else
        for k, v in pairs(tbl) do
            if v then out[#out + 1] = tostring(k):lower() end
        end
    end
    table.sort(out)
    return out
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local ranks = facts.isa_ranks or {}
        local defaultLvl = facts.default_isa or facts.default_level or "rv64gc"

        local function isa_rank(lvl)
            local k = tostring(lvl or defaultLvl):lower()
            if ranks[k] ~= nil then return tonumber(ranks[k]) end
            if k == "native" then return 99 end
            return nil
        end

        local function isa_compatible(reqLvl, reqExts, hostLvl, hostExts)
            local rl = tostring(reqLvl or defaultLvl):lower()
            local hl = tostring(hostLvl or defaultLvl):lower()
            if rl == "native" and hl ~= "native" then
                return false, "riscv64 artifact built with -march=native is not portable to host " .. hl
            end
            local rr, hr = isa_rank(rl), isa_rank(hl)
            if not rr then
                if rl ~= hl then
                    return false, "riscv64 artifact requires unrecognized ISA level '" .. rl .. "'"
                end
            elseif not hr or rr > hr then
                return false, string.format("riscv64 artifact requires %s > host %s", rl, hl)
            end
            if type(reqExts) == "table" and type(hostExts) == "table" and next(hostExts) ~= nil then
                for _, ext in ipairs(iter_flag_list(reqExts)) do
                    if not hostExts[ext] then
                        return false, "riscv64 host CPU missing extension '" .. ext .. "'"
                    end
                end
            end
            return true, nil
        end

        local function compiler_flags(isa, opts)
            local march = (not isa or isa == "" or isa == "baseline") and defaultLvl or tostring(isa)
            local mabi = (opts and opts.abi) or facts.abi or "lp64d"
            return { "-march=" .. march, "-mabi=" .. mabi }
        end

        local function verify_macros(macros)
            if not macros["__riscv"] then
                return false, "riscv64 target requires __riscv macro"
            end
            if tostring(macros["__riscv_xlen"] or "") ~= "64" then
                return false, "riscv64 target requires __riscv_xlen == 64 (got " .. tostring(macros["__riscv_xlen"]) .. ")"
            end
            return true
        end

        local function identity_part(f)
            local mabi = tostring((f and f.abi) or facts.abi or "lp64d"):lower()
            local lvl = tostring((f and f.isa) or defaultLvl):lower()
            return "riscv64-" .. mabi .. "-" .. lvl
        end

        local axis = {
            name = "arch",
            priority = 20,
            identity_part = identity_part,
            slot_key_part = identity_part,
            runtime_requirement = function(f)
                return {
                    arch = "riscv64",
                    bits = 64,
                    endian = "little",
                    abi = tostring((f and f.abi) or facts.abi or "lp64d"),
                    isa = tostring((f and f.isa) or defaultLvl):lower(),
                    required_flags = (f and type(f.required_flags) == "table") and iter_flag_list(f.required_flags) or nil,
                }
            end,
            probe_host = function(_, opts)
                opts = opts or {}
                local lvl, exts = parse_riscv_isa(fs)
                return {
                    arch = "riscv64",
                    family = "riscv",
                    bits = 64,
                    endian = "little",
                    abi = opts.abi or facts.abi or "lp64d",
                    isa = opts.isa or lvl,
                    cpu_flags = exts,
                }
            end,
            inspect_artifact = function(sc, prefix)
                local svcs = (sc and sc.services_in and sc:services_in("binfmt")) or {}
                if #svcs == 0 then
                    local bf = sc and sc.service and sc:service("binfmt") or nil
                    if bf then svcs = { { impl = bf } } end
                end
                if #svcs == 0 then return nil end
                local arches, totalBins = {}, 0
                for _, item in ipairs(svcs) do
                    local bf = item and item.impl
                    if bf and type(bf.scan_prefix) == "function" then
                        for _, b in ipairs(bf.scan_prefix(prefix) or {}) do
                            totalBins = totalBins + 1
                            if b.arch then arches[#arches + 1] = b.arch end
                        end
                    end
                end
                return {
                    arch = "riscv64",
                    bits = 64,
                    endian = "little",
                    observed_arches = util.uniq(arches),
                    binary_count = totalBins,
                }
            end,
            satisfies_declared = function(obs)
                local diags = {}
                if type(obs) ~= "table" then return diags end
                for _, a in ipairs(obs.observed_arches or {}) do
                    if a ~= "riscv64" then
                        diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "observed binary arch='" .. tostring(a) .. "' inside riscv64 slot" }
                    end
                end
                return diags
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.arch and host.arch and art.arch ~= host.arch then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "artifact arch=" .. tostring(art.arch) .. " != host riscv64" }
                end
                if art.abi and host.abi and art.abi ~= host.abi then
                    diags[#diags + 1] = { code = "E_RISCV_ABI_MISMATCH", message = "riscv64 ABI mismatch: " .. tostring(art.abi) .. " != " .. tostring(host.abi) }
                end
                local ok, err = isa_compatible(art.isa, art.required_flags, host.isa, host.cpu_flags)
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
                                diags[#diags + 1] = { code = "E_RISCV_ABI_MISMATCH", message = "mixed riscv64 ABIs in link closure: " .. seenAbi .. " vs " .. a.abi }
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
            services = { arch = { riscv64 = { name = "riscv64", impl = api, priority = 20 } } },
        }
    end,
}
