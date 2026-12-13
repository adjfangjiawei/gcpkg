-- Toolchain driver plugin: GCC (`core-ports/toolchains/gcc--gnu/driver.lua`)
--
-- Owns ALL GCC discovery, versioned gcc/g++ probing, cross-prefix resolution,
-- GCC-safe `-fuse-ld=` handling (GCC rejects absolute paths in `-fuse-ld=`),
-- `-march=`/`-O*`/`-fPIC`/`-std=` flags, ELF `.comment` signature, and GNU
-- libstdc++ ABI flags so `lua/gcpkg/toolchain.lua` stays pure microkernel.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local paths = require("gcpkg.paths")
local yaml = require("gcpkg.yaml")

local _portDir = _G.GCPKG_PORT_DIR
local _dmeta = {}
if _portDir then
    local fp = util.join(_portDir, "features.yaml")
    if fs.isfile(fp) then
        local ok, parsed = pcall(yaml.parse, fs.read(fp) or "")
        if ok and type(parsed) == "table" and type(parsed.toolchain_driver) == "table" then
            _dmeta = parsed.toolchain_driver
        end
    end
end

local function list_to_set(list)
    local s = {}
    for _, v in ipairs(list or {}) do s[v] = true end
    return s
end

local _flagSpecRaw = _dmeta.compile_flag_spec or {}
local M = {
    name = _dmeta.name or "gcc",
    abi_family = _dmeta.abi_family or "gcc",
    aliases = _dmeta.aliases or {},
    default_cc = _dmeta.default_cc or "gcc",
    default_cxx = _dmeta.default_cxx or "g++",
    default_linkage = _dmeta.default_linkage or "shared",
    forced_stdlib = _dmeta.forced_stdlib or "libstdc++",
    stdlib_support = _dmeta.stdlib_support or {},
    stdlib_aliases = _dmeta.stdlib_aliases or {},
    doctor_tools = _dmeta.doctor_tools or {},
    elf_comment_signatures = _dmeta.elf_comment_signatures or {},
    compile_flag_spec = {
        compile_only = list_to_set(_flagSpecRaw.compile_only),
        preprocess = list_to_set(_flagSpecRaw.preprocess),
        output = list_to_set(_flagSpecRaw.output),
    },
}

local function basename(p)
    return tostring(p or ""):match("([^/\\]+)$") or tostring(p or "")
end

local function getenv(k)
    return gcpkg.sys.getenv(k) or ""
end

local function path_sep_pat()
    return (gcpkg.sys.os() == "windows") and "[^;]+" or "[^:]+"
end

local function has_bin(dir, name)
    local p = util.join(dir, name)
    if fs.isfile(p) then return p end
    if gcpkg.sys.os() == "windows" then
        local pe = util.join(dir, name .. ".exe")
        if fs.isfile(pe) then return pe end
    end
    return nil
end

function M.matches(binary)
    local b = basename(binary):lower():gsub("%.exe$", "")
    return b:find("gcc", 1, true) ~= nil or b:find("g++", 1, true) ~= nil or
           b == "cc" or b == "c++"
end

function M.default_binary(kind)
    return (kind == "cxx") and "g++" or "gcc"
end

function M.adapt_cross_compiler(kind, value, source, tc)
    if not tc.is_cross() then return value, source end
    local prefix = tc.cross_prefix()
    if not prefix or prefix == "" then return value, source end
    local b = basename(value):lower():gsub("%.exe$", "")
    local drv = (b:find("g++", 1, true) or b:find("c++", 1, true) or kind == "cxx") and "g++" or "gcc"
    local crossName = prefix .. drv
    if tc.path_has_program(crossName) then
        return crossName, "cross-" .. tostring(source or "gcc")
    end
    return value, source
end

function M.resolve_compiler(kind, tc, opts)
    opts = opts or {}
    local isCxx = (kind == "cxx")
    local names = isCxx
        and (_dmeta.cxx_candidates or { "g++" })
        or  (_dmeta.cc_candidates or { "gcc" })

    if opts.fallback and getenv("GCPKG_ALLOW_GCC_FALLBACK") ~= "1" then
        return nil
    end

    local okStore, storeRoot = pcall(function() return paths.store_root() end)
    if okStore and storeRoot and storeRoot ~= "" then
        local pkgDir = util.join(storeRoot, "pkg")
        if fs.isdir(pkgDir) then
            local entries = fs.listdir(pkgDir) or {}
            table.sort(entries, function(a, b) return a > b end)
            for _, entry in ipairs(entries) do
                if entry:match("^gcc") or entry:match("__gcc") then
                    for _, n in ipairs(names) do
                        local cand = has_bin(util.join(pkgDir, entry, "bin"), n)
                        if cand then
                            return M.adapt_cross_compiler(kind, cand, "store:" .. entry, tc)
                        end
                    end
                end
            end
        end
    end

    local pathEnv = getenv("PATH")
    if pathEnv == "" then pathEnv = "/usr/bin:/bin" end
    for dir in pathEnv:gmatch(path_sep_pat()) do
        for _, n in ipairs(names) do
            local cand = has_bin(dir, n)
            if cand then
                local src = opts.fallback and "gcc (GCPKG_ALLOW_GCC_FALLBACK=1)" or "gcc"
                return M.adapt_cross_compiler(kind, cand, src, tc)
            end
        end
    end

    if opts.fallback then
        return isCxx and "g++" or "gcc", "gcc (GCPKG_ALLOW_GCC_FALLBACK=1)"
    end
    return nil
end

function M.resolve_linker(tc)
    if tc and tc.path_has_program("ld.lld") then
        return "ld.lld", "lld"
    end
    if tc and tc.path_has_program("ld.bfd") then
        return "ld.bfd", "bfd"
    end
    return "ld", "fallback:ld"
end

function M.linker_flags(ld, ldSrc, ccPath, tc)
    if not ld or ld == "" or ldSrc == "fallback:ld" then return {} end
    local base = basename(ld):lower():gsub("%.exe$", "")
    if base == "ld" or base == "ld.bfd" or base == "bfd" then
        return ldSrc == "configured" and { "-fuse-ld=bfd" } or {}
    end
    -- GCC rejects absolute paths in `-fuse-ld=/path/to/ld.lld`: only pass bare
    -- `-fuse-ld=lld` when unversioned `ld.lld` is discoverable on PATH.
    if base == "lld" or base == "ld.lld" or base:match("^ld%.lld%-(%d+)$") then
        if tc.path_has_program("ld.lld") then
            return { "-fuse-ld=lld" }
        end
        return {}
    end
    if base == "mold" or base == "gold" then
        return { "-fuse-ld=" .. base }
    end
    return {}
end

function M.bintool(name, ccPath, tc)
    if tc.is_cross() then
        local prefix = tc.cross_prefix()
        if prefix and prefix ~= "" and tc.path_has_program(prefix .. name) then
            return prefix .. name
        end
    end
    return nil
end

function M.isa_flag(isa, arch)
    if not isa or isa == "" then return nil end
    local norm = tostring(isa):lower()
    if norm == "native" then return "-march=native" end
    if norm == "x86-64-v1" or norm == "baseline" then
        if arch == "x86_64" or arch == "amd64" then return "-march=x86-64" end
        return nil
    end
    return "-march=" .. norm
end

function M.build_type_flags(bt)
    local btf = _dmeta.build_type_flags or {}
    local key = tostring(bt or "Release"):lower()
    return btf[key] or btf.release or "-O2 -DNDEBUG"
end

function M.pic_flag()
    return _dmeta.pic_flag or "-fPIC"
end

function M.std_flag(lang, std)
    if not std or std == "" then return nil end
    local s = tostring(std)
    if lang == "cxx" or lang == "c++" then
        if not s:match("^%-std=") then return "-std=c++" .. s:gsub("^c%+%+", "") end
        return s
    end
    if not s:match("^%-std=") then return "-std=c" .. s:gsub("^c", "") end
    return s
end

function M.compile_flags(tc, prof)
    local out = {}
    if tc.is_cross() then
        local sysroot = tc.sysroot()
        if sysroot then out[#out + 1] = "--sysroot=" .. sysroot end
    end
    local isaFlag = M.isa_flag(prof.isa, prof.arch)
    if isaFlag then out[#out + 1] = isaFlag end
    return out
end

function M.cxx_abi_flags(tc, prof)
    if prof.cxx11_abi == 0 then
        return { "-D_GLIBCXX_USE_CXX11_ABI=0" }
    end
    return {}
end

function M.abi_link_flags()
    return {}
end

function M.compile_shared_plugin(opts, tc)
    local exec = require("gcpkg.exec")
    local lang = opts.lang == "cxx" and "cxx" or "cc"
    local compiler = opts.compiler or tc.compiler(lang)
    local cmd = { compiler, "-shared", "-fPIC", "-O2" }
    for _, def in ipairs(opts.defines or {}) do cmd[#cmd + 1] = "-D" .. def end
    for _, inc in ipairs(opts.includes or {}) do cmd[#cmd + 1] = "-I" .. inc end
    for _, fl in ipairs(opts.cflags or {}) do cmd[#cmd + 1] = fl end
    for _, src in ipairs(opts.sources or {}) do cmd[#cmd + 1] = src end
    for _, obj in ipairs(opts.objects or {}) do cmd[#cmd + 1] = obj end
    cmd[#cmd + 1] = "-o"
    cmd[#cmd + 1] = opts.output
    for _, ld in ipairs(opts.libdirs or {}) do cmd[#cmd + 1] = "-L" .. ld end
    for _, rp in ipairs(opts.rpaths or {}) do cmd[#cmd + 1] = "-Wl,-rpath," .. rp end
    for _, fl in ipairs(opts.ldflags or {}) do cmd[#cmd + 1] = fl end
    for _, lib in ipairs(opts.libs or {}) do
        if lib:sub(1, 1) == "-" or lib:find("/", 1, true) then
            cmd[#cmd + 1] = lib
        else
            cmd[#cmd + 1] = "-l" .. lib
        end
    end
    exec.run(cmd, { log = opts.log, quiet = opts.quiet ~= false, toolchain = false })
    return opts.output
end

return M
