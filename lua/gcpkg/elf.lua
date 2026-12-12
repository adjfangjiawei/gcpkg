-- gcpkg.elf -- Zero-bloat ELF & static-archive ABI inspector.
--
-- Extracts real binary compatibility facts:
--   * PT_INTERP (glibc vs musl dynamic loader)
--   * DT_NEEDED (SONAMEs -> 4-ring classification, libc & C++ runtime detection)
--   * DT_RPATH / DT_RUNPATH (to decide whether patchelf is actually needed!)
--   * VERNEED maximum required GLIBC_*, GLIBCXX_*, CXXABI_* versions
--   * .note.gnu.property x86-64-v2/v3/v4 ISA markers
--   * .nv_fatbin presence (embedded CUDA device code) + cuobjdump SM/PTX list
--   * Static `.a` archive C++ stdlib symbol audit (`std::__1` vs `std::__cxx11`)
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local abi = require("gcpkg.abi")
local exec = require("gcpkg.exec")
local M = { _tools = nil }

local function read_head(path, nbytes)
    if fs.read_head then
        return fs.read_head(path, nbytes)
    end
    local full = fs.read(path)
    return full and full:sub(1, nbytes) or nil
end

function M.is_elf(path)
    if not fs.isfile(path) then return false end
    local magic = read_head(path, 4)
    return magic ~= nil and magic:sub(1, 4) == "\127ELF"
end

local function find_bin(names, extraDirs)
    for _, d in ipairs(extraDirs or {}) do
        for _, n in ipairs(names) do
            local p = util.join(d, n)
            if fs.isfile(p) then return p end
        end
    end
    local pathEnv = gcpkg.sys.getenv("PATH") or "/usr/bin:/bin"
    local sepPat = (gcpkg.sys.os() == "windows") and "[^;]+" or "[^:]+"
    for d in pathEnv:gmatch(sepPat) do
        for _, n in ipairs(names) do
            local p = util.join(d, n)
            if fs.isfile(p) then return p end
        end
    end
    return nil
end

local function resolve_tools()
    if M._tools then return M._tools end
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    local llvmDirs = (okTc and tc.llvm_dirs and tc.llvm_dirs()) or {}
    M._tools = {
        readelf = find_bin({ "llvm-readelf", "readelf" }, llvmDirs),
        nm = find_bin({ "llvm-nm", "nm" }, llvmDirs),
        cuobjdump = find_bin({ "cuobjdump" }, { "/usr/local/cuda/bin" }),
    }
    return M._tools
end

--- Pure-Lua ELF64 fallback (reads e_machine and PT_INTERP without external tools).
local function lua_elf64_basic(path)
    local buf = read_head(path, 4096)
    if not buf or #buf < 64 or buf:sub(1, 4) ~= "\127ELF" then
        return nil
    end
    local class = buf:byte(5)  -- 1=32bit, 2=64bit
    local data = buf:byte(6)   -- 1=LE, 2=BE
    if class ~= 2 or data ~= 1 then
        return { is_elf = true }
    end
    local e_machine = string.unpack("<I2", buf, 19)
    local e_phoff = string.unpack("<I8", buf, 33)
    local e_phentsize = string.unpack("<I2", buf, 55)
    local e_phnum = string.unpack("<I2", buf, 57)

    local machine = ({
        [62] = "x86_64",
        [183] = "aarch64",
        [243] = "riscv64",
        [3] = "x86",
    })[e_machine] or tostring(e_machine)

    local interp = nil
    local hasDynamic = false
    if e_phoff > 0 and e_phnum > 0 and e_phentsize >= 56 then
        for i = 0, math.min(e_phnum - 1, 64) do
            local off = e_phoff + i * e_phentsize + 1
            if off + 55 <= #buf then
                local p_type = string.unpack("<I4", buf, off)
                if p_type == 3 then -- PT_INTERP
                    local p_offset = string.unpack("<I8", buf, off + 8)
                    local p_filesz = string.unpack("<I8", buf, off + 32)
                    if p_filesz > 0 and p_filesz < 512 and (p_offset + p_filesz) <= #buf then
                        interp = buf:sub(p_offset + 1, p_offset + p_filesz):gsub("%z.*$", "")
                    end
                elseif p_type == 2 then -- PT_DYNAMIC
                    hasDynamic = true
                end
            end
        end
    end
    return {
        is_elf = true,
        machine = machine,
        interp = interp,
        is_static = (not hasDynamic) and (interp == nil),
    }
end

local function add_unique(list, seen, val)
    if val and val ~= "" and not seen[val] then
        seen[val] = true
        list[#list + 1] = val
    end
end

--- Inspect `.comment` section of an ELF or `.a` archive via `readelf -p .comment`
--- to extract real compiler provenance (`"gcc"` vs `"clang"`).
function M.detect_compilers(path)
    local tools = resolve_tools()
    if not tools.readelf or not fs.isfile(path) then return {} end
    local ok, out, code = pcall(exec.capture, { tools.readelf, "-p", ".comment", path }, { toolchain = false })
    if not ok or code ~= 0 or type(out) ~= "string" or out == "" then return {} end
    local comps, seen = {}, {}
    local low = out:lower()
    if low:find("clang ", 1, true) then
        add_unique(comps, seen, "clang")
    end
    if out:find("GCC:", 1, true) then
        add_unique(comps, seen, "gcc")
    end
    table.sort(comps)
    return comps
end

--- Inspect a single ELF file (executable or `.so`).
function M.inspect_file(path)
    if not M.is_elf(path) then return nil end
    local res = {
        path = path,
        machine = nil,
        is_static = false,
        interp = nil,
        needed = {},
        rpaths = {},
        max_glibc = nil,
        max_glibcxx = nil,
        max_cxxabi = nil,
        isa_levels = {},
        has_nv_fatbin = false,
        cuda_sms = {},
        cuda_ptx = {},
        cxx_runtimes = {},
        libc_flavors = {},
        highest_ring = 0,
    }
    local seenNeeded, seenRpath, seenIsa, seenCxx, seenLibc = {}, {}, {}, {}, {}

    local tools = resolve_tools()
    local readelfOk = false
    if tools.readelf then
        local ok, out, code = pcall(exec.capture, {
            tools.readelf, "-h", "-l", "-d", "-V", "-n", "-S", path,
        }, { toolchain = false })
        if ok and code == 0 and type(out) == "string" and out ~= "" then
            readelfOk = true
            -- Machine
            local mach = out:match("Machine:%s*([^\r\n]+)")
            if mach then
                if mach:find("X86%-64") or mach:find("x86%-64") then res.machine = "x86_64"
                elseif mach:find("AArch64") then res.machine = "aarch64"
                elseif mach:find("RISC%-V") then res.machine = "riscv64"
                end
            end

            -- PT_INTERP
            local interp = out:match("%[Requesting program interpreter:%s*([^%]]+)%]")
                        or out:match("INTERP[^\r\n]*\r?\n%s*%[Requesting program interpreter:%s*([^%]]+)%]")
            if interp then res.interp = util.trim(interp) end

            -- Dynamic section presence (match program header or dynamic section heading, not arbitrary symbols)
            local hasDynamic = (out:find("Dynamic section at offset", 1, true) ~= nil)
                            or (out:match("\n%s*DYNAMIC%s+") ~= nil)

            -- DT_NEEDED, DT_RPATH, DT_RUNPATH
            for line in out:gmatch("[^\r\n]+") do
                local needed = line:match("%(NEEDED%)%s+Shared library:%s*%[([^%]]+)%]")
                if needed then
                    add_unique(res.needed, seenNeeded, needed)
                end
                local rp = line:match("%(RPATH%)%s+Library rpath:%s*%[([^%]]+)%]")
                        or line:match("%(RUNPATH%)%s+Library runpath:%s*%[([^%]]+)%]")
                if rp then
                    for seg in rp:gmatch("[^:]+") do
                        add_unique(res.rpaths, seenRpath, seg)
                    end
                end
            end

            -- Symbol versions (GLIBC_*, GLIBCXX_*, CXXABI_*)
            for v in out:gmatch("GLIBC_(%d+%.%d+[%.%d]*)") do
                res.max_glibc = abi.max_version(res.max_glibc, v)
            end
            for v in out:gmatch("GLIBCXX_(%d+%.%d+[%.%d]*)") do
                res.max_glibcxx = abi.max_version(res.max_glibcxx, v)
            end
            for v in out:gmatch("CXXABI_(%d+%.%d+[%.%d]*)") do
                res.max_cxxabi = abi.max_version(res.max_cxxabi, v)
            end

            -- x86-64-v2/v3/v4 GNU property notes
            for v in out:gmatch("x86%-64%-v(%d)") do
                add_unique(res.isa_levels, seenIsa, "x86-64-v" .. v)
            end

            -- CUDA fatbin section
            if out:find("nv_fatbin", 1, true) then
                res.has_nv_fatbin = true
            end

            res.is_static = (not hasDynamic) and (res.interp == nil) and (#res.needed == 0)
        end
    end
    if not readelfOk then
        local basic = lua_elf64_basic(path)
        if basic then
            res.machine = basic.machine
            res.interp = basic.interp
            res.is_static = basic.is_static == true
        end
    end

    -- Derive libc flavors, C++ runtimes, and highest coupling ring from PT_INTERP + DT_NEEDED
    if res.interp then
        if res.interp:find("ld%-musl") then
            add_unique(res.libc_flavors, seenLibc, "musl")
        elseif res.interp:find("ld%-linux") then
            add_unique(res.libc_flavors, seenLibc, "glibc")
        end
    end
    for _, soname in ipairs(res.needed) do
        local ring, tag = abi.classify_soname(soname)
        if ring > res.highest_ring then res.highest_ring = ring end
        if tag == "glibc" or tag == "glibc-loader" then
            add_unique(res.libc_flavors, seenLibc, "glibc")
        elseif tag == "musl" or tag == "musl-loader" then
            add_unique(res.libc_flavors, seenLibc, "musl")
        elseif tag == "libstdc++" then
            add_unique(res.cxx_runtimes, seenCxx, "libstdc++")
        elseif tag == "libc++" or tag == "libc++abi" then
            add_unique(res.cxx_runtimes, seenCxx, "libc++")
        end
    end
    if res.has_nv_fatbin then
        res.highest_ring = math.max(res.highest_ring, abi.RING.KERNEL_DRIVER)
        if tools.cuobjdump then
            local ok, out, code = pcall(exec.capture, { tools.cuobjdump, "--list-elf", path }, { toolchain = false })
            local seenSm = {}
            if ok and code == 0 and out then
                for sm in out:gmatch("sm_(%d+)") do
                    add_unique(res.cuda_sms, seenSm, "sm_" .. sm)
                end
            end
            local ok2, out2, code2 = pcall(exec.capture, { tools.cuobjdump, "--list-ptx", path }, { toolchain = false })
            local seenPtx = {}
            if ok2 and code2 == 0 and out2 then
                for sm in out2:gmatch("sm_(%d+)") do
                    add_unique(res.cuda_ptx, seenPtx, "compute_" .. sm)
                end
                for sm in out2:gmatch("compute_(%d+)") do
                    add_unique(res.cuda_ptx, seenPtx, "compute_" .. sm)
                end
            end
        end
    end

    return res
end

--- Inspect a static archive (`.a`) to detect whether it references `libc++`
--- (`std::__1`) or `libstdc++` (`std::__cxx11` / `_ZNSs` / `std::ios_base`).
function M.inspect_archive(path)
    local tools = resolve_tools()
    if not tools.nm or not fs.isfile(path) then return nil end
    local ok, out, code = pcall(exec.capture, { tools.nm, "-g", path }, { toolchain = false })
    if not ok or code ~= 0 or type(out) ~= "string" then return nil end
    local runtimes, seen = {}, {}
    if out:find("_ZNSt3__1", 1, true) or out:find("_ZNKSt3__1", 1, true)
       or out:find("St3__1", 1, true) then
        add_unique(runtimes, seen, "libc++")
    end
    if out:find("_ZNSt7__cxx11", 1, true) or out:find("_ZNKSt7__cxx11", 1, true)
       or out:find("_ZNSt8ios_base", 1, true) or out:find("_ZSt17__throw_bad_alloc", 1, true)
       or out:find("St7__cxx11", 1, true) then
        add_unique(runtimes, seen, "libstdc++")
    end
    return {
        path = path,
        cxx_runtimes = runtimes,
        has_cxx_symbols = #runtimes > 0,
        compilers = M.detect_compilers(path),
    }
end

local function walk_shallow(dir, maxDepth, depth, out)
    depth = depth or 0
    out = out or {}
    if depth > maxDepth or not fs.isdir(dir) then return out end
    for _, name in ipairs(fs.listdir(dir) or {}) do
        local p = util.join(dir, name)
        if fs.isdir(p) then
            walk_shallow(p, maxDepth, depth + 1, out)
        elseif fs.isfile(p) then
            out[#out + 1] = p
        end
    end
    return out
end

--- Inspect an entire installed prefix and return a compact `elf_audit` table
--- suitable for persisting inside `manifest.json`.
function M.inspect_prefix(prefix, oldStore, opts)
    opts = opts or {}
    local summary = {
        elf_count = 0,
        static_only = true,
        has_shared_libs = false,
        archive_count = 0,
        detected_linkage = "none",
        compilers = {},
        archive_compilers = {},
        interps = {},
        needed = {},
        rpaths = {},
        has_old_store_rpath = false,
        max_glibc = nil,
        max_glibcxx = nil,
        max_cxxabi = nil,
        isa_levels = {},
        has_nv_fatbin = false,
        cuda_sms = {},
        cuda_ptx = {},
        cxx_runtimes = {},
        libc_flavors = {},
        highest_ring = 0,
        archive_cxx_runtimes = {},
    }
    if not prefix or not fs.isdir(prefix) then
        summary.static_only = false
        return summary
    end

    local seenInterp, seenNeeded, seenRpath, seenIsa = {}, {}, {}, {}
    local seenSm, seenPtx, seenCxx, seenLibc, seenArCxx = {}, {}, {}, {}, {}
    local seenComp, seenArComp = {}, {}

    local elfCandidates, seenRealElf = {}, {}
    local function pushElf(f)
        local rp = (fs.realpath and fs.realpath(f)) or f
        if not seenRealElf[rp] and M.is_elf(f) then
            seenRealElf[rp] = true
            elfCandidates[#elfCandidates + 1] = f
            return true
        end
        return false
    end
    for _, sub in ipairs({ "bin", "sbin" }) do
        for _, f in ipairs(walk_shallow(util.join(prefix, sub), 2)) do
            pushElf(f)
        end
    end
    local archives, seenRealAr = {}, {}
    for _, sub in ipairs({ "lib", "lib64" }) do
        for _, f in ipairs(walk_shallow(util.join(prefix, sub), 2)) do
            local name = util.basename(f)
            if name:match("%.so") then
                if pushElf(f) then summary.has_shared_libs = true end
            elseif name:match("%.a$") then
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

    for _, f in ipairs(elfCandidates) do
        local info = M.inspect_file(f)
        if info then
            summary.elf_count = summary.elf_count + 1
            if not info.is_static then summary.static_only = false end
            for _, c in ipairs(M.detect_compilers(f)) do
                add_unique(summary.compilers, seenComp, c)
            end
            add_unique(summary.interps, seenInterp, info.interp)
            for _, n in ipairs(info.needed) do add_unique(summary.needed, seenNeeded, n) end
            for _, rp in ipairs(info.rpaths) do
                add_unique(summary.rpaths, seenRpath, rp)
                if oldStore and oldStore ~= "" and rp:find(oldStore, 1, true) then
                    summary.has_old_store_rpath = true
                end
            end
            summary.max_glibc = abi.max_version(summary.max_glibc, info.max_glibc)
            summary.max_glibcxx = abi.max_version(summary.max_glibcxx, info.max_glibcxx)
            summary.max_cxxabi = abi.max_version(summary.max_cxxabi, info.max_cxxabi)
            for _, l in ipairs(info.isa_levels) do add_unique(summary.isa_levels, seenIsa, l) end
            if info.has_nv_fatbin then summary.has_nv_fatbin = true end
            for _, sm in ipairs(info.cuda_sms) do add_unique(summary.cuda_sms, seenSm, sm) end
            for _, ptx in ipairs(info.cuda_ptx) do add_unique(summary.cuda_ptx, seenPtx, ptx) end
            for _, r in ipairs(info.cxx_runtimes) do add_unique(summary.cxx_runtimes, seenCxx, r) end
            for _, l in ipairs(info.libc_flavors) do add_unique(summary.libc_flavors, seenLibc, l) end
            if info.highest_ring > summary.highest_ring then
                summary.highest_ring = info.highest_ring
            end
        end
    end

    if summary.elf_count == 0 then
        summary.static_only = false
    end

    -- Sample static archives (cap at 12 largest/first to keep install fast)
    if opts.inspect_archives ~= false then
        for i = 1, math.min(#archives, 12) do
            local ai = M.inspect_archive(archives[i])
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

    if summary.has_shared_libs and summary.archive_count > 0 then
        summary.detected_linkage = "mixed"
    elseif summary.has_shared_libs then
        summary.detected_linkage = "shared"
    elseif summary.archive_count > 0 then
        summary.detected_linkage = "static"
    end

    table.sort(summary.needed)
    table.sort(summary.interps)
    table.sort(summary.isa_levels)
    table.sort(summary.cxx_runtimes)
    table.sort(summary.libc_flavors)
    table.sort(summary.compilers)
    table.sort(summary.archive_compilers)
    return summary
end

return M
