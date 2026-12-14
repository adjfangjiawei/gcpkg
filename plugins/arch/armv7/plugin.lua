-- ARMv7 (32-bit) CPU Architecture Factor Plugin (Boundaries #64, #66, #68).
-- Explicitly distinguishes incompatible `eabihf` (hard-float, Linux SBCs) vs
-- `armeabi-v7a` / `softfp` (Android 32-bit) float ABIs and VFPv3-D16/NEON FPU capabilities!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function read_armv7_features(fs)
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
        local defaultLvl = facts.default_isa or facts.default_level or "armv7-a"
        local defaultFpu = facts.default_fpu or "vfpv3-d16"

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
                return false, "armv7 artifact built with -march=native is not portable to host " .. hl
            end
            local rr, hr = isa_rank(rl), isa_rank(hl)
            if not rr then
                if rl ~= hl then
                    return false, "armv7 artifact requires unrecognized ISA level '" .. rl .. "'"
                end
            elseif not hr or rr > hr then
                return false, string.format("armv7 artifact requires %s > host %s", rl, hl)
            end
            if type(reqFlags) == "table" and type(hostFlags) == "table" and next(hostFlags) ~= nil then
                for _, f in ipairs(iter_flag_list(reqFlags)) do
                    if not hostFlags[f] then
                        return false, "armv7 host missing FPU/SIMD feature '" .. f .. "'"
                    end
                end
            end
            return true, nil
        end

        local function compiler_flags(isa, opts)
            opts = opts or {}
            local march = (not isa or isa == "" or isa == "baseline") and defaultLvl or tostring(isa)
            local floatAbi = (opts.abi == "softfp" or opts.abi == "armeabi-v7a") and "softfp" or "hard"
            local fpu = opts.fpu or defaultFpu
            return { "-march=" .. march, "-mfloat-abi=" .. floatAbi, "-mfpu=" .. fpu }
        end

        local function verify_macros(macros)
            if macros["__aarch64__"] or macros["_M_ARM64"] then
                return false, "compiler targets 64-bit aarch64, not 32-bit armv7"
            end
            if not (macros["__arm__"] or macros["_M_ARM"]) then
                return false, "armv7 target requires __arm__ or _M_ARM macro"
            end
            if macros["__ARMEB__"] then
                return false, "compiler targets big-endian ARM, not little-endian armv7"
            end
            return true
        end

        local function identity_part(f)
            local abiName = tostring((f and f.abi) or facts.abi or "eabihf"):lower()
            local lvl = tostring((f and f.isa) or defaultLvl):lower()
            local fpu = tostring((f and f.fpu) or defaultFpu):lower()
            local key = "armv7-" .. abiName
            if lvl ~= "baseline" and lvl ~= "armv7-a" then
                key = key .. "-" .. lvl
            end
            if fpu ~= defaultFpu then
                key = key .. "-" .. fpu
            end
            return key
        end

        local axis = {
            name = "arch",
            priority = 20,
            identity_part = identity_part,
            slot_key_part = identity_part,
            runtime_requirement = function(f)
                return {
                    arch = "armv7",
                    bits = 32,
                    endian = "little",
                    abi = tostring((f and f.abi) or facts.abi or "eabihf"),
                    isa = tostring((f and f.isa) or defaultLvl):lower(),
                    fpu = tostring((f and f.fpu) or defaultFpu):lower(),
                    required_flags = (f and type(f.required_flags) == "table") and iter_flag_list(f.required_flags) or nil,
                }
            end,
            probe_host = function(_, opts)
                opts = opts or {}
                local flags = read_armv7_features(fs)
                return {
                    arch = "armv7",
                    family = "arm",
                    bits = 32,
                    endian = "little",
                    abi = opts.abi or facts.abi or "eabihf",
                    isa = opts.isa or (flags["idiva"] and "armv7ve" or "armv7-a"),
                    fpu = opts.fpu or (flags["neon"] and "neon" or defaultFpu),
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
                    arch = "armv7",
                    bits = 32,
                    endian = "little",
                    observed_arches = util.uniq(arches),
                    binary_count = totalBins,
                }
            end,
            satisfies_declared = function(obs)
                local diags = {}
                if type(obs) ~= "table" then return diags end
                for _, a in ipairs(obs.observed_arches or {}) do
                    if a ~= "armv7" then
                        diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "observed binary arch='" .. tostring(a) .. "' inside armv7 slot" }
                    end
                end
                return diags
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.arch and host.arch and art.arch ~= host.arch then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "artifact arch=" .. tostring(art.arch) .. " != host armv7" }
                end
                if art.abi and host.abi and art.abi ~= host.abi then
                    diags[#diags + 1] = { code = "E_ARM_FLOAT_ABI_MISMATCH", message = "ARM float ABI mismatch: " .. tostring(art.abi) .. " != " .. tostring(host.abi) }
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
                                diags[#diags + 1] = { code = "E_ARM_FLOAT_ABI_MISMATCH", message = "mixed ARM float ABIs in link closure: " .. seenAbi .. " vs " .. a.abi }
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
            services = { arch = { armv7 = { name = "armv7", impl = api, priority = 20 } } },
        }
    end,
}
