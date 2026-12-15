-- Pure Lua 5.4 ELF32/ELF64 (little-endian & big-endian) binary parser.
-- Shared orthogonally by Linux, FreeBSD, Android, OpenBSD, NetBSD (Boundary #65).
-- Parses ELF headers, PT_INTERP, PT_LOAD p_align, SHT_DYNAMIC (with stripped-ELF PT_DYNAMIC
-- fallback via PT_LOAD vaddr mapping), colon-split DT_RPATH/DT_RUNPATH, SHT_GNU_VERNEED,
-- `.note.gnu.property` (x86-64 ISA level v1..v4 + AArch64 BTI/PAC), Android DT_ANDROID_REL, and `.comment`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function read_cstr(buf, offset)
    if not offset or offset < 0 or offset >= #buf then return "" end
    local z = buf:find("\0", offset + 1, true)
    if not z then return buf:sub(offset + 1) end
    return buf:sub(offset + 1, z - 1)
end

local function align_up(n, a)
    local r = n % a
    return (r == 0) and n or (n + (a - r))
end

local function split_colon_paths(str, out)
    if type(str) ~= "string" or str == "" then return end
    for part in str:gmatch("[^:]+") do
        if part ~= "" then out[#out + 1] = part end
    end
end

-- Parse `.note.gnu.property` (NT_GNU_PROPERTY_TYPE_0 = 5, owner "GNU\0")
local function parse_gnu_properties(buf, startOff, size, class, ep, gnuNotes, outProps)
    local align = (class == 2) and 8 or 4
    local pos = startOff
    local limit = math.min(#buf, startOff + size)
    local ntProp0 = tonumber(gnuNotes.NT_GNU_PROPERTY_TYPE_0) or 5
    local propX86Isa = tonumber(gnuNotes.GNU_PROPERTY_X86_ISA_1_NEEDED) or 0xc0008002
    local propArm64 = tonumber(gnuNotes.GNU_PROPERTY_AARCH64_FEATURE_1_AND) or 0xc0000000

    local guard = 0
    while pos + 12 <= limit and guard < 128 do
        guard = guard + 1
        local namesz, descsz, ntype = string.unpack(ep .. "I4I4I4", buf, pos + 1)
        local nameOff = pos + 12
        local descOff = align_up(nameOff + namesz, align)
        local nextPos = align_up(descOff + descsz, align)
        if descOff > limit or nextPos <= pos then break end

        local owner = (namesz > 0 and nameOff + namesz <= limit) and read_cstr(buf, nameOff) or ""
        if owner == "GNU" and ntype == ntProp0 and descOff + descsz <= limit then
            local p = descOff
            local pLimit = descOff + descsz
            local pGuard = 0
            while p + 8 <= pLimit and pGuard < 128 do
                pGuard = pGuard + 1
                local prType, prDatasz = string.unpack(ep .. "I4I4", buf, p + 1)
                local dataOff = p + 8
                local pNext = align_up(dataOff + prDatasz, align)
                if dataOff + prDatasz > pLimit or pNext <= p then break end
                if prDatasz >= 4 then
                    local bitsVal = string.unpack(ep .. "I4", buf, dataOff + 1)
                    if prType == propX86Isa then
                        local cur = outProps.x86_isa_mask or 0
                        outProps.x86_isa_mask = cur | bitsVal
                    elseif prType == propArm64 then
                        local cur = outProps.aarch64_feat_mask or 0
                        outProps.aarch64_feat_mask = cur | bitsVal
                    end
                end
                p = pNext
            end
        end
        pos = nextPos
    end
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
    local dynTags = (facts and facts.dynamic_tags) or {}
    local gnuNotes = (facts and facts.gnu_notes) or {}
    local arch = machines[tostring(e_machine)] or ("em_" .. tostring(e_machine))
    if e_machine == 21 and endian == "little" then arch = "ppc64le" end
    if e_machine == 243 and bits == 32 then arch = "riscv32" end

    -- Parse program headers (PT_INTERP, PT_LOAD for page_size & vaddr mapping, PT_DYNAMIC, PT_NOTE)
    local interp = nil
    local maxAlign = 0
    local loads = {}
    local ptDynamic = nil
    local ptNotes = {}
    if e_phoff > 0 and e_phnum > 0 and e_phentsize >= 32 then
        for i = 0, e_phnum - 1 do
            local off = e_phoff + i * e_phentsize
            if off + e_phentsize <= #buf then
                local p_type, p_offset, p_vaddr, p_filesz, p_memsz, p_align
                if class == 2 then
                    p_type = string.unpack(ep .. "I4", buf, off + 1)
                    p_offset, p_vaddr = string.unpack(ep .. "I8I8", buf, off + 9)
                    p_filesz, p_memsz, p_align = string.unpack(ep .. "I8I8I8", buf, off + 33)
                else
                    p_type, p_offset, p_vaddr = string.unpack(ep .. "I4I4I4", buf, off + 1)
                    p_filesz, p_memsz = string.unpack(ep .. "I4I4", buf, off + 17)
                    p_align = string.unpack(ep .. "I4", buf, off + 29)
                end
                if p_type == 3 and p_filesz > 0 and p_offset + p_filesz <= #buf then
                    interp = read_cstr(buf, p_offset)
                elseif p_type == 1 then
                    if p_align > maxAlign then maxAlign = p_align end
                    loads[#loads + 1] = { vaddr = p_vaddr, offset = p_offset, filesz = p_filesz, memsz = p_memsz }
                elseif p_type == 2 and p_filesz > 0 and p_offset + p_filesz <= #buf then
                    ptDynamic = { offset = p_offset, size = p_filesz }
                elseif p_type == 4 and p_filesz > 0 and p_offset + p_filesz <= #buf then
                    ptNotes[#ptNotes + 1] = { offset = p_offset, size = p_filesz }
                end
            end
        end
    end

    local function vaddr_to_off(va)
        for _, seg in ipairs(loads) do
            if va >= seg.vaddr and va < seg.vaddr + seg.filesz then
                return seg.offset + (va - seg.vaddr)
            end
        end
        return nil
    end

    -- Handle extended section count / SHN_XINDEX (0xffff) when section 0 is present
    local sections = {}
    if e_shoff > 0 and e_shentsize >= 40 and e_shoff + e_shentsize <= #buf then
        local realShNum = e_shnum
        local realShStrNdx = e_shstrndx
        if realShNum == 0 or realShStrNdx == 0xffff then
            local sh0Size, sh0Link
            if class == 2 then
                sh0Size, sh0Link = string.unpack(ep .. "I8I4", buf, e_shoff + 33)
            else
                sh0Size, sh0Link = string.unpack(ep .. "I4I4", buf, e_shoff + 21)
            end
            if realShNum == 0 then realShNum = sh0Size end
            if realShStrNdx == 0xffff then realShStrNdx = sh0Link end
        end
        e_shnum = math.min(realShNum, 4096)
        e_shstrndx = realShStrNdx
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
    local gnuProps = {}
    local parsedDynamic = false

    local dtNull = tonumber(dynTags.DT_NULL) or 0
    local dtNeeded = tonumber(dynTags.DT_NEEDED) or 1
    local dtStrtab = tonumber(dynTags.DT_STRTAB) or 5
    local dtSoname = tonumber(dynTags.DT_SONAME) or 14
    local dtRpath = tonumber(dynTags.DT_RPATH) or 15
    local dtRunpath = tonumber(dynTags.DT_RUNPATH) or 29
    local dtAndRel = tonumber(dynTags.DT_ANDROID_REL) or 1610612751
    local dtAndRela = tonumber(dynTags.DT_ANDROID_RELA) or 1610612753

    local function parse_dynamic_entries(dynOff, dynSize, strtabOff)
        local step = (class == 2) and 16 or 8
        local fmt = (class == 2) and (ep .. "i8I8") or (ep .. "i4I4")
        local limit = math.min(#buf, dynOff + dynSize)
        if not strtabOff then
            local p0 = dynOff
            while p0 + step <= limit do
                local tag, val = string.unpack(fmt, buf, p0 + 1)
                p0 = p0 + step
                if tag == dtNull then break end
                if tag == dtStrtab then
                    strtabOff = vaddr_to_off(val)
                    break
                end
            end
        end
        local pos = dynOff
        while pos + step <= limit do
            local tag, val = string.unpack(fmt, buf, pos + 1)
            pos = pos + step
            if tag == dtNull then break end
            if strtabOff then
                if tag == dtNeeded then
                    local s = read_cstr(buf, strtabOff + val)
                    if s ~= "" then needed[#needed + 1] = s end
                elseif tag == dtSoname then
                    soname = read_cstr(buf, strtabOff + val)
                elseif tag == dtRpath then
                    split_colon_paths(read_cstr(buf, strtabOff + val), rpaths)
                elseif tag == dtRunpath then
                    split_colon_paths(read_cstr(buf, strtabOff + val), runpaths)
                end
            end
            if tag == dtAndRel or tag == dtAndRela then
                hasAndroidRel = true
            end
        end
    end

    local parsedNoteProp = false
    for _, sec in pairs(sections) do
        local sname = sec_name(sec)
        if sec.type == 6 and sec.size > 0 and sec.offset + sec.size <= #buf then
            local dynstr = sections[sec.link]
            parse_dynamic_entries(sec.offset, sec.size, dynstr and dynstr.offset or nil)
            parsedDynamic = true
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
                    for _ = 1, math.min(vn_cnt, 512) do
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
        elseif sec.type == 7 and sec.size > 0 and sec.offset + sec.size <= #buf then
            parse_gnu_properties(buf, sec.offset, sec.size, class, ep, gnuNotes, gnuProps)
            if sname == ".note.gnu.property" then parsedNoteProp = true end
        elseif sname == ".comment" and sec.size > 0 and sec.offset + sec.size <= #buf then
            local raw = buf:sub(sec.offset + 1, sec.offset + sec.size)
            for item in raw:gmatch("[^%z]+") do
                if item ~= "" then comments[#comments + 1] = item end
            end
        end
    end

    -- Fallback for stripped ELFs lacking section headers
    if not parsedDynamic and ptDynamic then
        parse_dynamic_entries(ptDynamic.offset, ptDynamic.size, nil)
    end
    if not parsedNoteProp and #ptNotes > 0 then
        for _, noteSeg in ipairs(ptNotes) do
            parse_gnu_properties(buf, noteSeg.offset, noteSeg.size, class, ep, gnuNotes, gnuProps)
        end
    end

    -- Decode GNU property masks into high-level ISA/feature fields
    local x86IsaNeeded = nil
    if gnuProps.x86_isa_mask and gnuProps.x86_isa_mask > 0 then
        local m = gnuProps.x86_isa_mask
        if (m & 8) ~= 0 then x86IsaNeeded = "x86-64-v4"
        elseif (m & 4) ~= 0 then x86IsaNeeded = "x86-64-v3"
        elseif (m & 2) ~= 0 then x86IsaNeeded = "x86-64-v2"
        elseif (m & 1) ~= 0 then x86IsaNeeded = "x86-64-v1" end
    end
    local aarch64Feats = {}
    if gnuProps.aarch64_feat_mask and gnuProps.aarch64_feat_mask > 0 then
        if (gnuProps.aarch64_feat_mask & 1) ~= 0 then aarch64Feats[#aarch64Feats + 1] = "bti" end
        if (gnuProps.aarch64_feat_mask & 2) ~= 0 then aarch64Feats[#aarch64Feats + 1] = "pac" end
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
        x86_isa_needed = x86IsaNeeded,
        aarch64_features = aarch64Feats,
    }
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local NON_ELF_EXT = {
            [".h"] = true, [".hpp"] = true, [".hh"] = true, [".hxx"] = true, [".inc"] = true,
            [".c"] = true, [".cc"] = true, [".cpp"] = true, [".cxx"] = true, [".s"] = true,
            [".lua"] = true, [".yaml"] = true, [".yml"] = true, [".json"] = true,
            [".txt"] = true, [".md"] = true, [".pc"] = true, [".cmake"] = true,
            [".a"] = true, [".o"] = true, [".la"] = true, [".sh"] = true,
            [".bat"] = true, [".ps1"] = true, [".py"] = true, [".def"] = true,
        }
        local scanCache = {}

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
                if scanCache[prefix] ~= nil then
                    return scanCache[prefix]
                end
                local out = {}
                for _, rel in ipairs(fs.walk_files(prefix) or {}) do
                    local ext = rel:match("(%.[^./\\]+)$")
                    local skip = rel:sub(1, 12) == "share/gcpkg/" or (ext and NON_ELF_EXT[ext:lower()])
                    if not skip then
                        local full = util.join(prefix, rel)
                        if not (fs.is_symlink and fs.is_symlink(full)) then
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
                    end
                end
                scanCache[prefix] = out
                return out
            end,
        }
        return {
            api = api,
            services = { binfmt = { elf = { name = "elf", impl = api, priority = 10 } } },
        }
    end,
}
