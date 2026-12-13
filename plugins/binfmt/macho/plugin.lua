-- Pure Lua 5.4 Mach-O (32/64/Universal Fat) parser (Boundary #65).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function read_cstr(buf, off)
    if not off or off < 0 or off >= #buf then return "" end
    local z = buf:find("\0", off + 1, true)
    return z and buf:sub(off + 1, z - 1) or buf:sub(off + 1)
end

local function parse_slice(buf, baseOff, facts)
    if #buf < baseOff + 28 then return nil end
    local magicLE = string.unpack("<I4", buf, baseOff + 1)
    local is64, ep
    if magicLE == 0xfeedfacf then is64, ep = true, "<"
    elseif magicLE == 0xfeedface then is64, ep = false, "<"
    elseif magicLE == 0xcffaedfe then is64, ep = true, ">"
    elseif magicLE == 0xcefaedfe then is64, ep = false, ">"
    else return nil end

    local cputype, _, filetype, ncmds = string.unpack(ep .. "I4I4I4I4", buf, baseOff + 5)
    local hdrSize = is64 and 32 or 28
    local pos = baseOff + hdrSize
    local needed, rpaths = {}, {}
    local idDylib = nil
    local hasCodeSig = false
    local minOs = nil

    for _ = 1, ncmds do
        if pos + 8 > #buf then break end
        local cmd, cmdsize = string.unpack(ep .. "I4I4", buf, pos + 1)
        if cmdsize < 8 or pos + cmdsize > #buf then break end
        if cmd == 12 or cmd == 0x80000018 then -- LC_LOAD_DYLIB / LC_LOAD_WEAK_DYLIB
            local strOff = string.unpack(ep .. "I4", buf, pos + 9)
            local s = read_cstr(buf, pos + strOff)
            if s ~= "" then needed[#needed + 1] = s end
        elseif cmd == 13 then -- LC_ID_DYLIB
            local strOff = string.unpack(ep .. "I4", buf, pos + 9)
            idDylib = read_cstr(buf, pos + strOff)
        elseif cmd == 0x8000001c then -- LC_RPATH
            local strOff = string.unpack(ep .. "I4", buf, pos + 9)
            local s = read_cstr(buf, pos + strOff)
            if s ~= "" then rpaths[#rpaths + 1] = s end
        elseif cmd == 29 then -- LC_CODE_SIGNATURE
            hasCodeSig = true
        elseif cmd == 50 and cmdsize >= 24 then -- LC_BUILD_VERSION
            local minos = string.unpack(ep .. "I4", buf, pos + 13)
            minOs = string.format("%d.%d.%d", (minos >> 16) & 0xffff, (minos >> 8) & 0xff, minos & 0xff)
        elseif cmd == 36 and cmdsize >= 16 then -- LC_VERSION_MIN_MACOSX
            local ver = string.unpack(ep .. "I4", buf, pos + 9)
            minOs = string.format("%d.%d.%d", (ver >> 16) & 0xffff, (ver >> 8) & 0xff, ver & 0xff)
        end
        pos = pos + cmdsize
    end

    local cpus = (facts and facts.cputypes) or {}
    return {
        binfmt = "macho",
        bits = is64 and 64 or 32,
        endian = (ep == "<") and "little" or "big",
        arch = cpus[tostring(cputype)] or ("cpu_" .. tostring(cputype)),
        filetype = filetype,
        id_dylib = idDylib,
        needed = util.uniq(needed),
        rpaths = util.uniq(rpaths),
        has_codesig = hasCodeSig,
        min_os = minOs,
    }
end

local function parse_macho_bytes(buf, facts)
    if type(buf) ~= "string" or #buf < 16 then return nil end
    local mBE = string.unpack(">I4", buf, 1)
    if mBE == 0xcafebabe then
        local nfat = string.unpack(">I4", buf, 5)
        if nfat > 0 and nfat <= 16 and #buf >= 8 + nfat * 20 then
            local off = string.unpack(">I4", buf, 17)
            local slice = parse_slice(buf, off, facts)
            if slice then slice.fat = true end
            return slice
        end
    end
    return parse_slice(buf, 0, facts)
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local api = {
            name = "macho",
            is_match = function(path)
                local h = fs.read_head(path, 4)
                if not h or #h < 4 then return false end
                local v = string.unpack("<I4", h, 1)
                return v == 0xfeedfacf or v == 0xfeedface or v == 0xcffaedfe or v == 0xcefaedfe or v == 0xbebafeca
            end,
            parse_bytes = function(buf) return parse_macho_bytes(buf, facts) end,
            parse_file = function(path)
                local data = fs.read(path)
                return data and parse_macho_bytes(data, facts) or nil
            end,
            scan_prefix = function(prefix)
                local out = {}
                for _, rel in ipairs(fs.walk_files(prefix) or {}) do
                    local full = util.join(prefix, rel)
                    local h = fs.read_head(full, 4)
                    if h and #h == 4 then
                        local info = parse_macho_bytes(fs.read(full), facts)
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
            services = { binfmt = { macho = { name = "macho", impl = api, priority = 20 } } },
        }
    end,
}
