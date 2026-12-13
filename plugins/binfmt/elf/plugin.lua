-- Pure Lua 5.4 ELF32/ELF64 (little-endian & big-endian) binary parser.
-- Shared orthogonally by Linux, FreeBSD, Android, OpenBSD, NetBSD (Boundary #65).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function read_cstr(buf, offset)
    if not offset or offset < 0 or offset >= #buf then return "" end
    local z = buf:find("\0", offset + 1, true)
    if not z then return buf:sub(offset + 1) end
    return buf:sub(offset + 1, z - 1)
end

local function parse_elf_bytes(buf, facts)
    if type(buf) ~= "string" or #buf < 52 then return nil end
    if buf:sub(1, 4) ~= "\127ELF" then return nil end

    local class = buf:byte(5)   -- 1 = ELF32, 2 = ELF64
    local data = buf:byte(6)    -- 1 = LE, 2 = BE
    local osabi = buf:byte(8)
    if (class ~= 1 and class ~= 2) or (data ~= 1 and data ~= 2) then return nil end

    local ep = (data == 1) and "<" or ">"
    local bits = (class == 2) and 64 or 32
    local endian = (data == 1) and "little" or "big"

    local e_type, e_machine, e_phoff, e_shoff, e_flags, e_phentsize, e_phnum, e_shentsize, e_shnum, e_shstrndx
    if class == 2 then
        if #buf < 64 then return nil end
        e_type, e_machine = string.unpack(ep .. "I2I2", buf, 17)
        e_phoff, e_shoff, e_flags = string.unpack(ep .. "I8I8I4", buf, 33)
        e_phentsize, e_phnum, e_shentsize, e_shnum, e_shstrndx = string.unpack(ep .. "I2I2I2I2I2", buf, 55)
    else
        e_type, e_machine = string.unpack(ep .. "I2I2", buf, 17)
        e_phoff, e_shoff, e_flags = string.unpack(ep .. "I4I4I4", buf, 29)
        e_phentsize, e_phnum, e_shentsize, e_shnum, e_shstrndx = string.unpack(ep .. "I2I2I2I2I2", buf, 43)
    end

    local machines = (facts and facts.machines) or {}
    local arch = machines[tostring(e_machine)] or ("em_" .. tostring(e_machine))
    if e_machine == 21 and endian == "little" then arch = "ppc64le" end
    if e_machine == 243 and bits == 32 then arch = "riscv32" end

    -- Parse program headers (PT_INTERP, PT_LOAD p_align for page_size audit)
    local interp = nil
    local maxAlign = 0
    if e_phoff > 0 and e_phnum > 0 and e_phentsize >= 32 then
        for i = 0, e_phnum - 1 do
            local off = e_phoff + i * e_phentsize
            if off + e_phentsize <= #buf then
                local p_type, p_offset, p_filesz, p_align
                if class == 2 then
                    p_type = string.unpack(ep .. "I4", buf, off + 1)
                    p_offset = string.unpack(ep .. "I8", buf, off + 9)
                    p_filesz = string.unpack(ep .. "I8", buf, off + 33)
                    p_align = string.unpack(ep .. "I8", buf, off + 49)
                else
                    p_type, p_offset = string.unpack(ep .. "I4I4", buf, off + 1)
                    p_filesz = string.unpack(ep .. "I4", buf, off + 17)
                    p_align = string.unpack(ep .. "I4", buf, off + 29)
                end
                if p_type == 3 and p_filesz > 0 and p_offset + p_filesz <= #buf then
                    interp = read_cstr(buf, p_offset)
                elseif p_type == 1 and p_align > maxAlign then
                    maxAlign = p_align
                end
            end
        end
    end

    -- Parse section headers for .dynamic, .dynstr, .gnu.version_r, .comment
    local sections = {}
    if e_shoff > 0 and e_shnum > 0 and e_shentsize >= 40 then
        for i = 0, e_shnum - 1 do
            local off = e_shoff + i * e_shentsize
            if off + e_shentsize <= #buf then
                local sh_name, sh_type, sh_offset, sh_size, sh_link, sh_entsize
                if class == 2 then
                    sh_name, sh_type = string.unpack(ep .. "I4I4", buf, off + 1)
                    sh_offset, sh_size, sh_link = string.unpack(ep .. "I8I8I4", buf, off + 25)
                    sh_entsize = string.unpack(ep .. "I8", buf, off + 57)
                else
                    sh_name, sh_type = string.unpack(ep .. "I4I4", buf, off + 1)
                    sh_offset, sh_size, sh_link = string.unpack(ep .. "I4I4I4", buf, off + 17)
                    sh_entsize = string.unpack(ep .. "I4", buf, off + 37)
                end
                sections[i] = {
                    name_off = sh_name, type = sh_type,
                    offset = sh_offset, size = sh_size,
                    link = sh_link, entsize = sh_entsize,
                }
            end
        end
    end

    local shstr = sections[e_shstrndx]
    local function sec_name(sec)
        if not shstr or not sec then return "" end
        return read_cstr(buf, shstr.offset + sec.name_off)
    end

    local needed, rpaths, runpaths, verneed, comments = {}, {}, {}, {}, {}
    local soname = nil
    local hasAndroidRel = false

    for _, sec in pairs(sections) do
        local sname = sec_name(sec)
        -- SHT_DYNAMIC (6)
        if sec.type == 6 and sec.size > 0 and sec.offset + sec.size <= #buf then
            local dynstr = sections[sec.link]
            local step = (class == 2) and 16 or 8
            local fmt = (class == 2) and (ep .. "i8I8") or (ep .. "i4I4")
            local pos = sec.offset
            local limit = sec.offset + sec.size
            while pos + step <= limit do
                local tag, val = string.unpack(fmt, buf, pos + 1)
                pos = pos + step
                if tag == 0 then break end
                if dynstr then
                    if tag == 1 then
                        local s = read_cstr(buf, dynstr.offset + val)
                        if s ~= "" then needed[#needed + 1] = s end
                    elseif tag == 14 then
                        soname = read_cstr(buf, dynstr.offset + val)
                    elseif tag == 15 then
                        local s = read_cstr(buf, dynstr.offset + val)
                        if s ~= "" then rpaths[#rpaths + 1] = s end
                    elseif tag == 29 then
                        local s = read_cstr(buf, dynstr.offset + val)
                        if s ~= "" then runpaths[#runpaths + 1] = s end
                    end
                end
                if tag == 1610612751 or tag == 1610612753 then
                    hasAndroidRel = true
                end
            end
        -- SHT_GNU_VERNEED (0x6ffffffe)
        elseif sec.type == 1879048190 and sec.size > 0 and sec.offset + sec.size <= #buf then
            local strtab = sections[sec.link]
            if strtab then
                local pos = sec.offset
                local limit = sec.offset + sec.size
                local guard = 0
                while pos + 16 <= limit and guard < 256 do
                    guard = guard + 1
                    local _, vn_cnt, vn_file, vn_aux, vn_next = string.unpack(ep .. "I2I2I4I4I4", buf, pos + 1)
                    local fileName = read_cstr(buf, strtab.offset + vn_file)
                    local auxPos = pos + vn_aux
                    for _ = 1, vn_cnt do
                        if auxPos + 16 > limit then break end
                        local _, _, _, vna_name, vna_next = string.unpack(ep .. "I4I2I2I4I4", buf, auxPos + 1)
                        local tagStr = read_cstr(buf, strtab.offset + vna_name)
                        if tagStr ~= "" then
                            verneed[#verneed + 1] = { file = fileName, version = tagStr }
                        end
                        if vna_next == 0 then break end
                        auxPos = auxPos + vna_next
                    end
                    if vn_next == 0 then break end
                    pos = pos + vn_next
                end
            end
        -- .comment section (compiler/linker audit)
        elseif sname == ".comment" and sec.size > 0 and sec.offset + sec.size <= #buf then
            local raw = buf:sub(sec.offset + 1, sec.offset + sec.size)
            for item in raw:gmatch("[^%z]+") do
                if item ~= "" then comments[#comments + 1] = item end
            end
        end
    end

    return {
        binfmt = "elf",
        bits = bits,
        endian = endian,
        osabi = osabi,
        type = e_type,
        machine = e_machine,
        arch = arch,
        flags = e_flags,
        abi = (e_machine == 21) and (((e_flags & 3) == 2) and "elfv2" or "elfv1") or nil,
        interp = interp,
        max_load_align = maxAlign,
        soname = soname,
        needed = util.uniq(needed),
        rpaths = util.uniq(rpaths),
        runpaths = util.uniq(runpaths),
        verneed = verneed,
        comments = util.uniq(comments),
        android_rel = hasAndroidRel,
    }
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local api = {
            name = "elf",
            is_match = function(path)
                local head = fs.read_head(path, 4)
                return head == "\127ELF"
            end,
            parse_bytes = function(buf)
                return parse_elf_bytes(buf, facts)
            end,
            parse_file = function(path)
                local head = fs.read_head(path, 4)
                if head ~= "\127ELF" then return nil end
                local data = fs.read(path)
                return parse_elf_bytes(data, facts)
            end,
            scan_prefix = function(prefix)
                local out = {}
                for _, rel in ipairs(fs.walk_files(prefix) or {}) do
                    local full = util.join(prefix, rel)
                    local head = fs.read_head(full, 4)
                    if head == "\127ELF" then
                        local info = parse_elf_bytes(fs.read(full), facts)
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
            services = { binfmt = { elf = { name = "elf", impl = api, priority = 10 } } },
        }
    end,
}
