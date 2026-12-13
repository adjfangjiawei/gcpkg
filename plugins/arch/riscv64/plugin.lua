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
    -- Single-letter base extensions after `rv64`
    local baseLetters = isaStr:match("^rv64([a-z]+)") or ""
    for i = 1, #baseLetters do
        exts[baseLetters:sub(i, i)] = true
    end
    -- Underscore-delimited multi-letter extensions (`_zba`, `_zbb`, `_zbs`, `_zfhmin`, ...)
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

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local ranks = facts.isa_ranks or {}

        local function isa_rank(lvl)
            local k = tostring(lvl or "rv64gc"):lower()
            return tonumber(ranks[k]) or (k == "native" and 99 or 1)
        end

        local function isa_compatible(reqLvl, reqExts, hostLvl, hostExts)
            local rl = tostring(reqLvl or "rv64gc"):lower()
            local hl = tostring(hostLvl or "rv64gc"):lower()
            if rl == "native" and hl ~= "native" then
                return false, "riscv64 artifact built with -march=native is not portable to host " .. hl
            end
            if isa_rank(rl) > isa_rank(hl) then
                return false, string.format("riscv64 artifact requires %s > host %s", rl, hl)
            end
            if type(reqExts) == "table" and type(hostExts) == "table" then
                for _, ext in ipairs(reqExts) do
                    if not hostExts[tostring(ext):lower()] then
                        return false, "riscv64 host CPU missing extension '" .. tostring(ext) .. "'"
                    end
                end
            end
            return true, nil
        end

        local function compiler_flags(isa, opts)
            local march = (not isa or isa == "" or isa == "baseline") and "rv64gc" or tostring(isa)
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

        local axis = {
            name = "arch",
            priority = 20,
            probe_host = function(_, opts)
                opts = opts or {}
                local lvl, exts = parse_riscv_isa(fs)
                return {
                    arch = "riscv64",
                    family = "riscv",
                    bits = 64,
                    endian = "little",
                    abi = opts.abi or "lp64d",
                    isa = opts.isa or lvl,
                    cpu_flags = exts,
                }
            end,
            slot_key_part = function(f)
                local mabi = tostring((f and f.abi) or "lp64d")
                local lvl = tostring((f and f.isa) or "rv64gc"):lower()
                return "riscv64-" .. mabi .. "-" .. lvl
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.arch and host.arch and art.arch ~= host.arch then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "artifact arch=" .. tostring(art.arch) .. " != host riscv64" }
                end
                if art.abi and host.abi and art.abi ~= host.abi then
                    diags[#diags + 1] = { code = "E_RISCV_ABI_MISMATCH", message = "riscv64 ABI mismatch: " .. tostring(art.abi) .. " != " .. tostring(host.abi) }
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
