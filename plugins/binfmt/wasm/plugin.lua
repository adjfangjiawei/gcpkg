-- Pure Lua 5.4 WebAssembly binary parser (Boundary #65).
-- Walks LEB128 sections to extract Import modules (`needed`), Memory64 (`bits`/`arch`),
-- `dylink.0` dynamic library dependencies, and LLVM `target_features` (`simd128`, `bulk-memory`, ...).
local util = require("gcpkg.util")

local function read_uleb(buf, pos, limit, maxBytes)
    local res, shift = 0, 0
    for _ = 1, (maxBytes or 5) do
        if pos > limit then return nil, pos end
        local b = buf:byte(pos)
        pos = pos + 1
        res = res | ((b & 0x7f) << shift)
        if (b & 0x80) == 0 then return res, pos end
        shift = shift + 7
    end
    return nil, pos
end

local function read_u32_leb(buf, pos, limit)
    return read_uleb(buf, pos, limit, 5)
end

local function read_name(buf, pos, limit)
    local len, p2 = read_u32_leb(buf, pos, limit)
    if not len or p2 + len - 1 > limit then return nil, limit + 1 end
    return buf:sub(p2, p2 + len - 1), p2 + len
end

local function skip_limits(buf, pos, limit)
    if pos > limit then return limit + 1, false end
    local flags = buf:byte(pos)
    pos = pos + 1
    local isMem64 = (flags & 4) ~= 0
    local maxB = isMem64 and 10 or 5
    local _, p2 = read_uleb(buf, pos, limit, maxB)
    pos = p2
    if (flags & 1) ~= 0 then
        local _, p3 = read_uleb(buf, pos, limit, maxB)
        pos = p3
    end
    return pos, isMem64
end

local function parse_wasm_bytes(buf)
    if type(buf) ~= "string" or #buf < 8 then return nil end
    if buf:sub(1, 4) ~= "\0asm" then return nil end
    local ver = string.unpack("<I4", buf, 5)
    local needed = {}
    local targetFeatures = {}
    local isMem64 = false

    local pos = 9
    local total = #buf
    local guard = 0
    while pos <= total and guard < 512 do
        guard = guard + 1
        local secId = buf:byte(pos)
        pos = pos + 1
        local secSize, pBody = read_u32_leb(buf, pos, total)
        if not secSize or pBody + secSize - 1 > total then break end
        local secEnd = pBody + secSize - 1

        if secId == 2 then
            -- Import Section: count * (mod_name, field_name, kind, desc)
            local cnt, p = read_u32_leb(buf, pBody, secEnd)
            if cnt then
                for _ = 1, math.min(cnt, 4096) do
                    local modName, p2 = read_name(buf, p, secEnd)
                    local _, p3 = read_name(buf, p2, secEnd)
                    if not modName or p3 > secEnd then break end
                    needed[#needed + 1] = modName
                    local kind = buf:byte(p3)
                    p = p3 + 1
                    if kind == 0 then -- func typeidx
                        _, p = read_u32_leb(buf, p, secEnd)
                    elseif kind == 1 then -- table: reftype + limits
                        p = p + 1
                        p = skip_limits(buf, p, secEnd)
                    elseif kind == 2 then -- mem: limits
                        local m64
                        p, m64 = skip_limits(buf, p, secEnd)
                        if m64 then isMem64 = true end
                    elseif kind == 3 then -- global: valtype + mut
                        p = p + 2
                    elseif kind == 4 then -- tag: attr + typeidx
                        p = p + 1
                        _, p = read_u32_leb(buf, p, secEnd)
                    else
                        break
                    end
                end
            end
        elseif secId == 5 then
            -- Memory Section: check memory64 flag
            local cnt, p = read_u32_leb(buf, pBody, secEnd)
            if cnt then
                for _ = 1, math.min(cnt, 64) do
                    local m64
                    p, m64 = skip_limits(buf, p, secEnd)
                    if m64 then isMem64 = true end
                end
            end
        elseif secId == 0 then
            -- Custom Section: parse `target_features` and `dylink.0`
            local cname, p = read_name(buf, pBody, secEnd)
            if cname == "target_features" then
                local cnt, p2 = read_u32_leb(buf, p, secEnd)
                p = p2
                if cnt then
                    for _ = 1, math.min(cnt, 128) do
                        if p > secEnd then break end
                        local prefix = buf:byte(p)
                        p = p + 1
                        local featName, p3 = read_name(buf, p, secEnd)
                        if not featName then break end
                        if prefix == 0x2b or prefix == 0x3d then -- '+' used or '=' required
                            targetFeatures[#targetFeatures + 1] = featName
                        end
                        p = p3
                    end
                end
            elseif cname == "dylink.0" then
                local subGuard = 0
                while p <= secEnd and subGuard < 32 do
                    subGuard = subGuard + 1
                    local subId = buf:byte(p)
                    p = p + 1
                    local subSize, pSub = read_u32_leb(buf, p, secEnd)
                    if not subSize or pSub + subSize - 1 > secEnd then break end
                    local subEnd = pSub + subSize - 1
                    if subId == 2 then -- WASM_DYLINK_NEEDED
                        local ncnt, pn = read_u32_leb(buf, pSub, subEnd)
                        if ncnt then
                            for _ = 1, math.min(ncnt, 256) do
                                local libName, pn2 = read_name(buf, pn, subEnd)
                                if not libName then break end
                                needed[#needed + 1] = libName
                                pn = pn2
                            end
                        end
                    end
                    p = subEnd + 1
                end
            end
        end
        pos = secEnd + 1
    end

    return {
        binfmt = "wasm",
        bits = isMem64 and 64 or 32,
        endian = "little",
        arch = isMem64 and "wasm64" or "wasm32",
        wasm_version = ver,
        memory64 = isMem64,
        needed = util.uniq(needed),
        target_features = util.uniq(targetFeatures),
    }
end

return {
    init = function(scope)
        local fs = scope:fs()
        local api = {
            name = "wasm",
            is_match = function(path) return fs.read_head(path, 4) == "\0asm" end,
            parse_bytes = parse_wasm_bytes,
            parse_file = function(path)
                if fs.read_head(path, 4) ~= "\0asm" then return nil end
                return parse_wasm_bytes(fs.read(path))
            end,
            scan_prefix = function(prefix)
                local out = {}
                for _, rel in ipairs(fs.walk_files(prefix) or {}) do
                    local full = util.join(prefix, rel)
                    if not (fs.is_symlink and fs.is_symlink(full)) then
                        if fs.read_head(full, 4) == "\0asm" then
                            local info = parse_wasm_bytes(fs.read(full))
                            if info then
                                info.path = full
                                info.rel_path = rel
                                out[#out + 1] = info
                            end
                        end
                    end
                end
                return out
            end,
        }
        return {
            api = api,
            services = { binfmt = { wasm = { name = "wasm", impl = api, priority = 40 } } },
        }
    end,
}
