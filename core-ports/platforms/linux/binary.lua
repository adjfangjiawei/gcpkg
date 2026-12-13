-- Linux ELF64 & static-archive binary inspector (`core-ports/platforms/linux/binary.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local abi = require("gcpkg.abi")
local cxxRules = require("gcpkg.cxx_abi_rules")
local exec = require("gcpkg.exec")
local yaml = require("gcpkg.yaml")

local _portDir = _G.GCPKG_PORT_DIR
local _bmeta = nil
local function bmeta()
    if _bmeta then return _bmeta end
    if _portDir then
        local p = util.join(_portDir, "features.yaml")
        if fs.isfile(p) then
            local ok, parsed = pcall(yaml.parse, fs.read(p) or "")
            if ok and type(parsed) == "table" and type(parsed.binary) == "table" then
                _bmeta = parsed.binary
                return _bmeta
            end
        end
    end
    _bmeta = {}
    return _bmeta
end

local M = { format = bmeta().format or "elf", _tools = nil }

local function read_head(path, nbytes)
    if fs.read_head then return fs.read_head(path, nbytes) end
    local full = fs.read(path)
    return full and full:sub(1, nbytes) or nil
end

function M.is_binary(path)
    if not fs.isfile(path) then return false end
    local magic = read_head(path, 4)
    return magic ~= nil and magic:sub(1, 4) == "\127ELF"
end
M.is_elf = M.is_binary

local function find_bin(names, extraDirs)
    for _, d in ipairs(extraDirs or {}) do
        for _, n in ipairs(names) do
            if n and n ~= "" then
                local p = util.join(d, n)
                if fs.isfile(p) then return p end
            end
        end
    end
    local pathEnv = gcpkg.sys.getenv("PATH") or "/usr/bin:/bin"
    for d in pathEnv:gmatch("[^:]+") do
        for _, n in ipairs(names) do
            if n and n ~= "" then
                local p = util.join(d, n)
                if fs.isfile(p) then return p end
            end
        end
    end
    return nil
end

local function resolve_bintool(name)
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    if okTc and tc then
        if type(tc.bintool) == "function" then
            local okB, b = pcall(tc.bintool, name)
            if okB and type(b) == "string" and b ~= "" then
                if fs.isfile(b) then return b end
                local found = find_bin({ b }, type(tc.tool_dirs) == "function" and tc.tool_dirs() or {})
                if found then return found end
            end
        end
        local extraDirs = (type(tc.tool_dirs) == "function") and tc.tool_dirs() or {}
        local found = find_bin({ name }, extraDirs)
        if found then return found end
    end
    return find_bin({ name }, {})
end

local function resolve_tools()
    if M._tools then return M._tools end
    local res = {}
    for _, name in ipairs(bmeta().bintools or { "readelf", "nm" }) do
        res[name] = resolve_bintool(name)
    end
    M._tools = res
    return M._tools
end

local function lua_elf64_basic(path)
    local buf = read_head(path, 4096)
    if not buf or #buf < 64 or buf:sub(1, 4) ~= "\127ELF" then return nil end
    if buf:byte(5) ~= 2 or buf:byte(6) ~= 1 then return { is_elf = true } end
    local e_machine = string.unpack("<I2", buf, 19)
    local e_phoff = string.unpack("<I8", buf, 33)
    local e_phentsize = string.unpack("<I2", buf, 55)
    local e_phnum = string.unpack("<I2", buf, 57)
    local machMap = bmeta().elf_machines or {}
    local machine = machMap[tostring(e_machine)] or machMap[e_machine] or tostring(e_machine)
    local interp, hasDynamic = nil, false
    if e_phoff > 0 and e_phnum > 0 and e_phentsize >= 56 then
        for i = 0, math.min(e_phnum - 1, 64) do
            local off = e_phoff + i * e_phentsize + 1
            if off + 55 <= #buf then
                local p_type = string.unpack("<I4", buf, off)
                if p_type == 3 then
                    local p_offset = string.unpack("<I8", buf, off + 8)
                    local p_filesz = string.unpack("<I8", buf, off + 32)
                    if p_filesz > 0 and p_filesz < 512 and (p_offset + p_filesz) <= #buf then
                        interp = buf:sub(p_offset + 1, p_offset + p_filesz):gsub("%z.*$", "")
                    end
                elseif p_type == 2 then
                    hasDynamic = true
                end
            end
        end
    end
    return { is_elf = true, machine = machine, interp = interp, is_static = (not hasDynamic) and (interp == nil) }
end

local function add_unique(list, seen, val)
    if val and val ~= "" and not seen[val] then
        seen[val] = true
        list[#list + 1] = val
    end
end

local function escape_pat(s)
    return tostring(s):gsub("([^%w])", "%%%1")
end

function M.detect_compilers(path, extraSigs)
    local tools = resolve_tools()
    if not tools.readelf or not fs.isfile(path) then return {} end
    local ok, out, code = pcall(exec.capture, { tools.readelf, "-p", ".comment", path }, { toolchain = false })
    if not ok or code ~= 0 or type(out) ~= "string" or out == "" then return {} end
    local sigs = {}
    for _, s in ipairs(extraSigs or {}) do sigs[#sigs + 1] = s end
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    if okTc and tc and type(tc.elf_comment_signatures) == "function" then
        for _, s in ipairs(tc.elf_comment_signatures() or {}) do sigs[#sigs + 1] = s end
    end
    local comps, seen = {}, {}
    local low = out:lower()
    for _, sig in ipairs(sigs) do
        local hay = sig.lower and low or out
        local pat = sig.lower and tostring(sig.pattern):lower() or tostring(sig.pattern)
        if pat ~= "" and hay:find(pat, 1, true) then
            add_unique(comps, seen, sig.family)
        end
    end
    table.sort(comps)
    return comps
end

function M.inspect_file(path, sectionInspectors)
    if not M.is_binary(path) then return nil end
    local rules = cxxRules.rules()
    local res = {
        path = path, machine = nil, is_static = false, interp = nil,
        needed = {}, rpaths = {},
        max_libc_versions = {}, max_stdlib_versions = {},
        max_glibc = nil, max_glibcxx = nil, max_cxxabi = nil,
        isa_levels = {}, cxx_runtimes = {}, libc_flavors = {}, highest_ring = 0,
    }
    local seenNeeded, seenRpath, seenIsa, seenCxx, seenLibc = {}, {}, {}, {}, {}

    local tools = resolve_tools()
    local readelfOut = nil
    if tools.readelf then
        local ok, out, code = pcall(exec.capture, {
            tools.readelf, "-h", "-l", "-d", "-V", "-n", "-S", path,
        }, { toolchain = false })
        if ok and code == 0 and type(out) == "string" and out ~= "" then
            readelfOut = out
            local mach = out:match("Machine:%s*([^\r\n]+)")
            if mach then
                for _, mp in ipairs(bmeta().machine_patterns or {}) do
                    if mp.pattern and mach:find(mp.pattern) then
                        res.machine = mp.arch
                        break
                    end
                end
            end
            local interp = out:match("%[Requesting program interpreter:%s*([^%]]+)%]")
                        or out:match("INTERP[^\r\n]*\r?\n%s*%[Requesting program interpreter:%s*([^%]]+)%]")
            if interp then res.interp = util.trim(interp) end
            local hasDynamic = (out:find("Dynamic section at offset", 1, true) ~= nil)
                            or (out:match("\n%s*DYNAMIC%s+") ~= nil)
            for line in out:gmatch("[^\r\n]+") do
                local needed = line:match("%(NEEDED%)%s+Shared library:%s*%[([^%]]+)%]")
                if needed then add_unique(res.needed, seenNeeded, needed) end
                local rp = line:match("%(RPATH%)%s+Library rpath:%s*%[([^%]]+)%]")
                        or line:match("%(RUNPATH%)%s+Library runpath:%s*%[([^%]]+)%]")
                if rp then
                    for seg in rp:gmatch("[^:]+") do add_unique(res.rpaths, seenRpath, seg) end
                end
            end
            for flavor, rt in pairs(rules.libc_runtimes or {}) do
                if type(rt) == "table" and type(rt.symbol_prefix) == "string" and rt.symbol_prefix ~= "" then
                    local pat = escape_pat(rt.symbol_prefix) .. "(%d+%.%d+[%.%d]*)"
                    for v in out:gmatch(pat) do
                        res.max_libc_versions[flavor] = abi.max_version(res.max_libc_versions[flavor], v)
                    end
                    if res.max_libc_versions[flavor] and rt.version_floor then
                        res.max_glibc = abi.max_version(res.max_glibc, res.max_libc_versions[flavor])
                    end
                end
            end
            for stdName, rt in pairs(rules.stdlib_runtimes or {}) do
                if type(rt) == "table" then
                    if type(rt.symbol_prefix) == "string" and rt.symbol_prefix ~= "" then
                        local pat = escape_pat(rt.symbol_prefix) .. "(%d+%.%d+[%.%d]*)"
                        for v in out:gmatch(pat) do
                            res.max_stdlib_versions[stdName] = abi.max_version(res.max_stdlib_versions[stdName], v)
                        end
                        if res.max_stdlib_versions[stdName] and rt.host_max_symbol_field then
                            res[rt.host_max_symbol_field] = res.max_stdlib_versions[stdName]
                        end
                    end
                    if type(rt.abi_symbol_prefix) == "string" and rt.abi_symbol_prefix ~= "" then
                        local pat = escape_pat(rt.abi_symbol_prefix) .. "(%d+%.%d+[%.%d]*)"
                        for v in out:gmatch(pat) do
                            res.max_cxxabi = abi.max_version(res.max_cxxabi, v)
                        end
                    end
                end
            end
            for v in out:gmatch("x86%-64%-v(%d)") do
                add_unique(res.isa_levels, seenIsa, "x86-64-v" .. v)
            end
            res.is_static = (not hasDynamic) and (res.interp == nil) and (#res.needed == 0)
        end
    end
    if not readelfOut then
        local basic = lua_elf64_basic(path)
        if basic then
            res.machine = basic.machine
            res.interp = basic.interp
            res.is_static = basic.is_static == true
        end
    end

    if res.interp then
        for flavor, rt in pairs(rules.libc_runtimes or {}) do
            if type(rt) == "table" and type(rt.loader_patterns) == "table" then
                for _, pat in ipairs(rt.loader_patterns) do
                    if res.interp:find(pat) then add_unique(res.libc_flavors, seenLibc, flavor) end
                end
            end
        end
    end
    local libcTagMap, stdlibTagMap = {}, {}
    for flavor, rt in pairs(rules.libc_runtimes or {}) do
        if type(rt) == "table" and type(rt.soname_tags) == "table" then
            for _, t in ipairs(rt.soname_tags) do libcTagMap[t] = flavor end
        end
    end
    for stdName, rt in pairs(rules.stdlib_runtimes or {}) do
        if type(rt) == "table" and type(rt.soname_tags) == "table" then
            for _, t in ipairs(rt.soname_tags) do stdlibTagMap[t] = stdName end
        end
    end
    for _, soname in ipairs(res.needed) do
        local ring, tag = cxxRules.classify_soname(soname)
        if ring > res.highest_ring then res.highest_ring = ring end
        if libcTagMap[tag] then add_unique(res.libc_flavors, seenLibc, libcTagMap[tag]) end
        if stdlibTagMap[tag] then add_unique(res.cxx_runtimes, seenCxx, stdlibTagMap[tag]) end
    end

    local helpers = { abi = abi }
    for _, name in ipairs(util.keys(sectionInspectors or {})) do
        pcall(sectionInspectors[name], path, readelfOut, res, helpers)
    end
    local okHf, hfMod = pcall(require, "gcpkg.host_facts")
    if okHf and hfMod and type(hfMod.port_probes) == "function" then
        for _, plugin in ipairs(hfMod.port_probes()) do
            if type(plugin.elf_inspect) == "function" then
                pcall(plugin.elf_inspect, path, readelfOut, res, helpers)
            end
        end
    end
    return res
end

function M.inspect_archive(path, extraSigs)
    local tools = resolve_tools()
    if not tools.nm or not fs.isfile(path) then return nil end
    local ok, out, code = pcall(exec.capture, { tools.nm, "-g", path }, { toolchain = false })
    if not ok or code ~= 0 or type(out) ~= "string" then return nil end
    local runtimes, seen = {}, {}
    local symMap = cxxRules.stdlib_symbols()
    for _, stdName in ipairs(util.keys(symMap)) do
        for _, sym in ipairs(symMap[stdName] or {}) do
            if out:find(sym, 1, true) then
                add_unique(runtimes, seen, stdName)
                break
            end
        end
    end
    return {
        path = path, cxx_runtimes = runtimes,
        has_cxx_symbols = #runtimes > 0,
        compilers = M.detect_compilers(path, extraSigs),
    }
end

local function walk_shallow(dir, maxDepth, depth, out)
    depth = depth or 0
    out = out or {}
    if depth > maxDepth or not fs.isdir(dir) then return out end
    for _, name in ipairs(fs.listdir(dir) or {}) do
        local p = util.join(dir, name)
        if fs.isdir(p) then walk_shallow(p, maxDepth, depth + 1, out)
        elseif fs.isfile(p) then out[#out + 1] = p end
    end
    return out
end

function M.inspect_prefix(prefix, oldStore, opts, sectionInspectors, extraSigs)
    opts = opts or {}
    local summary = {
        binary_count = 0, elf_count = 0, static_only = true, has_shared_libs = false,
        archive_count = 0, detected_linkage = "none",
        compilers = {}, archive_compilers = {}, interps = {}, needed = {}, rpaths = {},
        has_old_store_rpath = false,
        max_libc_versions = {}, max_stdlib_versions = {},
        max_glibc = nil, max_glibcxx = nil, max_cxxabi = nil,
        isa_levels = {}, cxx_runtimes = {}, libc_flavors = {},
        highest_ring = 0, archive_cxx_runtimes = {},
    }
    if not prefix or not fs.isdir(prefix) then
        summary.static_only = false
        return summary
    end
    local seenInterp, seenNeeded, seenRpath, seenIsa = {}, {}, {}, {}
    local seenCxx, seenLibc, seenArCxx = {}, {}, {}
    local seenComp, seenArComp = {}, {}
    local elfCandidates, seenRealElf = {}, {}
    local function pushElf(f)
        local rp = (fs.realpath and fs.realpath(f)) or f
        if not seenRealElf[rp] and M.is_binary(f) then
            seenRealElf[rp] = true
            elfCandidates[#elfCandidates + 1] = f
            return true
        end
        return false
    end
    local bm = bmeta()
    for _, sub in ipairs(bm.bin_subdirs or { "bin", "sbin" }) do
        for _, f in ipairs(walk_shallow(util.join(prefix, sub), 2)) do pushElf(f) end
    end
    local archives, seenRealAr = {}, {}
    local sharedPat = bm.shared_pattern or "%.so"
    local archivePat = bm.archive_pattern or "%.a$"
    for _, sub in ipairs(bm.lib_subdirs or { "lib", "lib64" }) do
        for _, f in ipairs(walk_shallow(util.join(prefix, sub), 2)) do
            local name = util.basename(f)
            if name:match(sharedPat) then
                if pushElf(f) then summary.has_shared_libs = true end
            elseif name:match(archivePat) then
                local rp = (fs.realpath and fs.realpath(f)) or f
                if not seenRealAr[rp] then
                    seenRealAr[rp] = true
                    archives[#archives + 1] = f
                end
            end
        end
    end
    table.sort(archives)
    summary.archive_count = #archives

    local okHf, hfMod = pcall(require, "gcpkg.host_facts")
    local portProbes = (okHf and hfMod and type(hfMod.port_probes) == "function") and hfMod.port_probes() or {}

    for _, f in ipairs(elfCandidates) do
        local info = M.inspect_file(f, sectionInspectors)
        if info then
            summary.elf_count = summary.elf_count + 1
            summary.binary_count = summary.elf_count
            if not info.is_static then summary.static_only = false end
            for _, c in ipairs(M.detect_compilers(f, extraSigs)) do add_unique(summary.compilers, seenComp, c) end
            add_unique(summary.interps, seenInterp, info.interp)
            for _, n in ipairs(info.needed) do add_unique(summary.needed, seenNeeded, n) end
            for _, rp in ipairs(info.rpaths) do
                add_unique(summary.rpaths, seenRpath, rp)
                if oldStore and oldStore ~= "" and rp:find(oldStore, 1, true) then
                    summary.has_old_store_rpath = true
                end
            end
            for k, v in pairs(info.max_libc_versions or {}) do
                summary.max_libc_versions[k] = abi.max_version(summary.max_libc_versions[k], v)
            end
            for k, v in pairs(info.max_stdlib_versions or {}) do
                summary.max_stdlib_versions[k] = abi.max_version(summary.max_stdlib_versions[k], v)
            end
            summary.max_glibc = abi.max_version(summary.max_glibc, info.max_glibc)
            summary.max_glibcxx = abi.max_version(summary.max_glibcxx, info.max_glibcxx)
            summary.max_cxxabi = abi.max_version(summary.max_cxxabi, info.max_cxxabi)
            for _, l in ipairs(info.isa_levels) do add_unique(summary.isa_levels, seenIsa, l) end
            for _, r in ipairs(info.cxx_runtimes) do add_unique(summary.cxx_runtimes, seenCxx, r) end
            for _, l in ipairs(info.libc_flavors) do add_unique(summary.libc_flavors, seenLibc, l) end
            if info.highest_ring > summary.highest_ring then summary.highest_ring = info.highest_ring end
            for _, plugin in ipairs(portProbes) do
                if type(plugin.elf_merge) == "function" then pcall(plugin.elf_merge, summary, info) end
            end
        end
    end
    if summary.elf_count == 0 then summary.static_only = false end

    if opts.inspect_archives ~= false then
        local maxAr = tonumber(bm.max_archives_inspect) or 12
        for i = 1, math.min(#archives, maxAr) do
            local ai = M.inspect_archive(archives[i], extraSigs)
            if ai then
                for _, r in ipairs(ai.cxx_runtimes) do
                    add_unique(summary.archive_cxx_runtimes, seenArCxx, r)
                    add_unique(summary.cxx_runtimes, seenCxx, r)
                end
                for _, c in ipairs(ai.compilers or {}) do
                    add_unique(summary.archive_compilers, seenArComp, c)
                    add_unique(summary.compilers, seenComp, c)
                end
            end
        end
    end
    if summary.has_shared_libs and summary.archive_count > 0 then summary.detected_linkage = "mixed"
    elseif summary.has_shared_libs then summary.detected_linkage = "shared"
    elseif summary.archive_count > 0 then summary.detected_linkage = "static" end
    table.sort(summary.needed); table.sort(summary.interps); table.sort(summary.isa_levels)
    table.sort(summary.cxx_runtimes); table.sort(summary.libc_flavors)
    table.sort(summary.compilers); table.sort(summary.archive_compilers)
    return summary
end

return M
