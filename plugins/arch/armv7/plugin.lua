-- ARMv7 (32-bit) CPU Architecture Factor Plugin (Boundaries #64, #66, #68).
-- Explicitly distinguishes incompatible `eabihf` (hard-float, Linux SBCs) vs
-- `armeabi-v7a` (softfp, Android 32-bit) float ABIs and VFPv3/NEON FPU capabilities!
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

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local ranks = facts.isa_ranks or {}

        local function isa_rank(lvl)
            local k = tostring(lvl or "armv7-a"):lower()
            return tonumber(ranks[k]) or (k == "native" and 99 or 1)
        end

        local function isa_compatible(reqLvl, reqFlags, hostLvl, hostFlags)
            local rl = tostring(reqLvl or "armv7-a"):lower()
            local hl = tostring(hostLvl or "armv7-a"):lower()
            if rl == "native" and hl ~= "native" then
                return false, "armv7 artifact built with -march=native is not portable to host " .. hl
            end
            if isa_rank(rl) > isa_rank(hl) then
                return false, string.format("armv7 artifact requires %s > host %s", rl, hl)
            end
            if type(reqFlags) == "table" and type(hostFlags) == "table" then
                for _, f in ipairs(reqFlags) do
                    if not hostFlags[tostring(f):lower()] then
                        return false, "armv7 host missing FPU/SIMD feature '" .. tostring(f) .. "'"
                    end
                end
            end
            return true, nil
        end

        local function compiler_flags(isa, opts)
            opts = opts or {}
            local march = (not isa or isa == "" or isa == "baseline") and "armv7-a" or tostring(isa)
            local floatAbi = (opts.abi == "softfp" or opts.abi == "armeabi-v7a") and "softfp" or "hard"
            local fpu = opts.fpu or "vfpv3-d16"
            return { "-march=" .. march, "-mfloat-abi=" .. floatAbi, "-mfpu=" .. fpu }
        end

        local function verify_macros(macros)
            if macros["__aarch64__"] or macros["_M_ARM64"] then
                return false, "compiler targets 64-bit aarch64, not 32-bit armv7"
            end
            if not (macros["__arm__"] or macros["_M_ARM"]) then
                return false, "armv7 target requires __arm__ or _M_ARM macro"
            end
            return true
        end

        local axis = {
            name = "arch",
            priority = 20,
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
                    cpu_flags = flags,
                }
            end,
            slot_key_part = function(f)
                return "armv7-" .. tostring((f and f.abi) or "eabihf")
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.arch and host.arch and art.arch ~= host.arch then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "artifact arch=" .. tostring(art.arch) .. " != host armv7" }
                end
                if art.abi and host.abi and art.abi ~= host.abi then
                    diags[#diags + 1] = { code = "E_ARM_FLOAT_ABI_MISMATCH", message = "ARM float ABI mismatch: " .. tostring(art.abi) .. " != " .. tostring(host.abi) }
                end
                local ok, err = isa_compatible(art.isa, art.cpu_flags, host.isa, host.cpu_flags)
                if not ok then diags[#diags + 1] = { code = "E_ISA_INCOMPATIBLE", message = err } end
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
