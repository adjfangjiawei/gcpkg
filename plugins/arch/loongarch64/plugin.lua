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
        local levelFlags = facts.level_flags or {}
        local defaultLvl = facts.default_isa or facts.default_level or "la464"

        local function detect_level(flags)
            for _, lvl in ipairs(facts.detect_order or {}) do
                local req = levelFlags[lvl] or {}
                local ok = (#req > 0)
                for _, f in ipairs(req) do
                    if not flags[f] then ok = false; break end
                end
                if ok then return lvl end
            end
            return defaultLvl
        end

        local function isa_rank(lvl)
            local k = tostring(lvl or defaultLvl):lower()
            if ranks[k] ~= nil then return tonumber(ranks[k]) end
            if k == "native" then return 99 end
            return nil
        end

        local function isa_compatible(reqLvl, reqFlags, hostLvl, hostFlags)
            local rl = tostring(reqLvl or defaultLvl):lower()
            local hl = tostring(hostLvl or defaultLvl):lower()
            if rl == "native" and hl ~= "native" then
                return false, "loongarch64 artifact built with -march=native is not portable to host " .. hl
            end
            local rr, hr = isa_rank(rl), isa_rank(hl)
            if not rr then
                if rl ~= hl then
                    return false, "loongarch64 artifact requires unrecognized ISA level '" .. rl .. "'"
                end
            elseif not hr or rr > hr then
                return false, string.format("loongarch64 artifact requires %s > host %s", rl, hl)
            end
            if type(reqFlags) == "table" and type(hostFlags) == "table" and next(hostFlags) ~= nil then
                for _, f in ipairs(iter_flag_list(reqFlags)) do
                    if not hostFlags[f] then
                        return false, "loongarch64 host CPU missing extension '" .. f .. "'"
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
            if not macros["__loongarch64"] then
                return false, "loongarch64 target requires __loongarch64 macro"
            end
            if macros["__loongarch_grlen"] and tostring(macros["__loongarch_grlen"]) ~= "64" then
                return false, "loongarch64 requires __loongarch_grlen == 64"
            end
            return true
        end

        local function identity_part(f)
            local mabi = tostring((f and f.abi) or facts.abi or "lp64d"):lower()
            local lvl = tostring((f and f.isa) or defaultLvl):lower()
            return "loongarch64-" .. mabi .. "-" .. lvl
        end

        local axis = {
            name = "arch",
            priority = 20,
            identity_part = identity_part,
            slot_key_part = identity_part,
            runtime_requirement = function(f)
                return {
                    arch = "loongarch64",
                    bits = 64,
                    endian = "little",
                    abi = tostring((f and f.abi) or facts.abi or "lp64d"),
                    isa = tostring((f and f.isa) or defaultLvl):lower(),
                    required_flags = (f and type(f.required_flags) == "table") and iter_flag_list(f.required_flags) or nil,
                }
            end,
            probe_host = function(_, opts)
                opts = opts or {}
                local flags = read_loongarch_features(fs)
                return {
                    arch = "loongarch64",
                    family = "loongarch",
                    bits = 64,
                    endian = "little",
                    abi = opts.abi or facts.abi or "lp64d",
                    isa = opts.isa or detect_level(flags),
                    cpu_flags = flags,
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
                    arch = "loongarch64",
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
                    if a ~= "loongarch64" then
                        diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "observed binary arch='" .. tostring(a) .. "' inside loongarch64 slot" }
                    end
                end
                return diags
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.arch and host.arch and art.arch ~= host.arch then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "artifact arch=" .. tostring(art.arch) .. " != host loongarch64" }
                end
                if art.abi and host.abi and art.abi ~= host.abi then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "loongarch64 ABI mismatch: " .. tostring(art.abi) .. " != " .. tostring(host.abi) }
                end
                local ok, err = isa_compatible(art.isa, art.required_flags, host.isa, host.cpu_flags)
                if not ok then diags[#diags + 1] = { code = "E_ISA_INCOMPATIBLE", message = err } end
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
                                diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "mixed loongarch64 ABIs in link closure: " .. seenAbi .. " vs " .. a.abi }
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
