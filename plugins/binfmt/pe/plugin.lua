-- Pure Lua 5.4 PE32/PE32+ parser (COFF header + Import Directory DLL list).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function read_cstr(buf, off)
    if not off or off < 0 or off >= #buf then return "" end
    local z = buf:find("\0", off + 1, true)
    return z and buf:sub(off + 1, z - 1) or buf:sub(off + 1)
end

local function parse_pe_bytes(buf, facts)
    if type(buf) ~= "string" or #buf < 64 then return nil end
    if buf:sub(1, 2) ~= "MZ" then return nil end
    local peOff = string.unpack("<I4", buf, 61)
    if peOff + 24 > #buf or buf:sub(peOff + 1, peOff + 4) ~= "PE\0\0" then return nil end

    local machine, numSections, _, _, _, optSize = string.unpack("<I2I2I4I4I4I2", buf, peOff + 5)
    local optOff = peOff + 24
    if optOff + optSize > #buf or optSize < 24 then return nil end
    local optMagic = string.unpack("<I2", buf, optOff + 1)
    local is64 = (optMagic == 0x20b)
    local dataDirOff = optOff + (is64 and 112 or 96)

    -- Parse section table for RVA -> file offset mapping
    local secOff = optOff + optSize
    local secs = {}
    for i = 0, numSections - 1 do
        local s = secOff + i * 40
        if s + 40 <= #buf then
            local vSize, vAddr, rawSize, rawPtr = string.unpack("<I4I4I4I4", buf, s + 9)
            secs[#secs + 1] = { vaddr = vAddr, vsize = math.max(vSize, rawSize), raw = rawPtr }
        end
    end
    local function rva_to_off(rva)
        for _, sec in ipairs(secs) do
            if rva >= sec.vaddr and rva < sec.vaddr + sec.vsize then
                return sec.raw + (rva - sec.vaddr)
            end
        end
        return nil
    end

    local needed = {}
    if dataDirOff + 16 <= #buf then
        local impRva, impSize = string.unpack("<I4I4", buf, dataDirOff + 9)
        local impOff = (impRva > 0 and impSize > 0) and rva_to_off(impRva) or nil
        if impOff then
            local pos = impOff
            local guard = 0
            while pos + 20 <= #buf and guard < 256 do
                guard = guard + 1
                local nameRva = string.unpack("<I4", buf, pos + 13)
                if nameRva == 0 then break end
                local nameOff = rva_to_off(nameRva)
                if nameOff then
                    local dll = read_cstr(buf, nameOff)
                    if dll ~= "" then needed[#needed + 1] = dll end
                end
                pos = pos + 20
            end
        end
    end

    local machines = (facts and facts.machines) or {}
    return {
        binfmt = "pe",
        bits = is64 and 64 or 32,
        endian = "little",
        machine = machine,
        arch = machines[tostring(machine)] or ("pe_" .. tostring(machine)),
        needed = util.uniq(needed),
    }
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local api = {
            name = "pe",
            is_match = function(path)
                local h = fs.read_head(path, 2)
                return h == "MZ"
            end,
            parse_bytes = function(buf) return parse_pe_bytes(buf, facts) end,
            parse_file = function(path)
                if fs.read_head(path, 2) ~= "MZ" then return nil end
                return parse_pe_bytes(fs.read(path), facts)
            end,
            scan_prefix = function(prefix)
                local out = {}
                for _, rel in ipairs(fs.walk_files(prefix) or {}) do
                    local full = util.join(prefix, rel)
                    if fs.read_head(full, 2) == "MZ" then
                        local info = parse_pe_bytes(fs.read(full), facts)
                        if info then
                            info.path = full
                            info.rel_path = rel
                            out[#out + 1] = info
                        end
                    end
                end
                return out
            end,
        }
        return {
            api = api,
            services = { binfmt = { pe = { name = "pe", impl = api, priority = 30 } } },
        }
    end,
}
