-- Compiler / cross-compilation toolchain resolution.
--
-- ONE place decides which C/C++ compiler every build uses. The default is
-- clang (including versioned names like clang-23 / clang++-23); gcc and MSVC
-- are never selected implicitly. WSL is Linux: gcpkg.sys.os() already reports
-- "linux" there. A native Windows build reports "windows" but only changes the
-- STATIC default policy (still clang, never cl.exe/MSVC). There is no Win32
-- runtime port and no WSL-specific branch.
--
-- Resolution is lazy: `check`, `ports`, `graph`, `proxy`, `--help`, ... never
-- probe the compiler. Actual builds call describe_once(), compiler(), env(),
-- cmake_args(), meson_args() etc. Configuration precedence is:
--   CLI > project (gcpkg.yaml / workspace.yaml) > user config.yaml > env > auto.
local util = require("gcpkg.util")
local paths = require("gcpkg.paths")
local fs = require("gcpkg.fs")
local M = { current = nil, cache = {}, described = false }

local TOOLCHAIN_KEYS = { "cc", "cxx", "ld", "linker", "target", "triple", "sysroot",
                         "cross_prefix", "llvm_home" }

local function getenv(k)
    return gcpkg.sys.getenv(k) or ""
end

local function nonempty(v)
    return type(v) == "string" and v ~= "" and v or nil
end

local function push(list, v)
    v = nonempty(v)
    if v then list[#list + 1] = v end
end

local function firstIn(list)
    for _, v in ipairs(list) do
        if nonempty(v) then return v end
    end
    return nil
end

local function basename(path)
    return tostring(path or ""):match("([^/\\]+)$") or tostring(path or "")
end

local function trim(s)
    return util.trim(s or "")
end

-- Static platform policy. Kept pure so unit tests can verify Windows defaults
-- without running on Windows. WSL/msys/POSIX-on-Windows all normalise to linux.
function M.normalize_platform(name)
    name = tostring(name or gcpkg.sys.os() or "linux"):lower()
    if name == "windows" or name == "win32" or name == "win64" or
       name == "win" or name:find("windows", 1, true) then
        return "windows"
    elseif name == "darwin" or name == "macos" or name == "osx" then
        return "darwin"
    end
    return "linux"  -- linux, wsl, msys, cygwin, ...
end

function M.platform_defaults(name)
    local platform = M.normalize_platform(name)
    -- clang-cl is clang, not MSVC, but plain clang/clang++ are preferred.
    -- cl.exe / msvc / gcc / g++ / cc / c++ are excluded from auto-detection.
    return {
        platform = platform,
        cc = { "clang", "clang-cl" },
        cxx = { "clang++", "clang-cpp", "clang-cl" },
        ld = { "ld.lld", "lld" },
        reject = { "cl.exe", "cl", "msvc", "gcc", "g++", "cc", "c++" },
        versioned = true,
    }
end

function M.parse_target(triple)
    triple = tostring(triple or "")
    local parts = util.split(triple, "-")
    local arch = parts[1] or "unknown"
    local rest = table.concat(parts, "-", 2)
    local androidApi = tonumber(rest:match("android(%d+)"))
    local system = "linux"
    if rest:find("mingw", 1, true) or rest:find("windows", 1, true) or
       rest:find("w64", 1, true) or rest:find("msvc", 1, true) then
        system = "windows"
    elseif rest:find("android", 1, true) then
        system = "android"
    elseif rest:find("apple", 1, true) or rest:find("darwin", 1, true) then
        system = "darwin"
    elseif rest:find("emscripten", 1, true) or arch == "wasm32" then
        system = "emscripten"
    elseif rest:find("freebsd", 1, true) then
        system = "freebsd"
    end
    local cmakeSystem = ({
        linux = "Linux", windows = "Windows", android = "Android", darwin = "Darwin",
        emscripten = "Emscripten", freebsd = "FreeBSD",
    })[system]
    local cpuFamily = ({
        x86_64 = "x86_64", amd64 = "x86_64",
        i386 = "x86", i486 = "x86", i586 = "x86", i686 = "x86",
        aarch64 = "aarch64", arm64 = "aarch64",
        arm = "arm", armv7 = "arm", armv7l = "arm",
        riscv64 = "riscv64", wasm32 = "wasm32",
        powerpc64le = "ppc64", s390x = "s390x",
    })[arch] or arch
    local endian = (arch == "s390x" or arch == "powerpc64") and "big" or "little"
    return {
        triple = triple, arch = arch, system = system,
        android_api = androidApi,
        cmake_system = cmakeSystem, meson_system = system,
        cpu_family = cpuFamily, cpu = arch, endian = endian,
        autotools_host = triple,
    }
end

function M.host_triple()
    local arch = gcpkg.sys.arch() or "unknown"
    local osName = M.normalize_platform()
    if osName == "darwin" then
        return arch .. "-apple-darwin"
    elseif osName == "windows" then
        return arch .. "-pc-windows-msvc"
    end
    return arch .. "-linux-gnu"
end

local function option(name, envNames, alias)
    local c = M.active()
    local list = {}
    push(list, c.cli[name])
    if alias then push(list, c.cli[alias]) end
    if c.triplet_cli and c.triplet then
        push(list, c.triplet[name])
        if alias then push(list, c.triplet[alias]) end
    end
    push(list, c.project[name])
    if alias then push(list, c.project[alias]) end
    if not c.triplet_cli and c.triplet then
        push(list, c.triplet[name])
        if alias then push(list, c.triplet[alias]) end
    end
    push(list, c.user[name])
    if alias then push(list, c.user[alias]) end
    for _, e in ipairs(envNames or {}) do push(list, getenv(e)) end
    return firstIn(list)
end

local function state_dir()
    local c = M.active()
    if nonempty(c.state_dir) then return c.state_dir end
    return paths.state_root()
end

function M.configure(o)
    o = o or {}
    M.current = {
        cli = {
            cc = o.cc, cxx = o.cxx, ld = o.ld, linker = o.linker,
            target = o.target, triple = o.triple,
            sysroot = o.sysroot, cross_prefix = o.cross_prefix,
            llvm_home = o.llvm_home,
            libc = o.libc, libc_version = o.libc_version,
            cxx_stdlib = o.cxx_stdlib, cxx11_abi = o.cxx11_abi,
            isa = o.isa, gpu_arch = o.gpu_arch,
            numa = o.numa, abi_backend = o.abi_backend,
        },
        triplet = type(o.triplet_preset) == "table" and o.triplet_preset or {},
        triplet_cli = o.triplet_cli == true,
        project = type(o.project) == "table" and o.project or {},
        project_abi = type(o.project_abi) == "table" and o.project_abi or {},
        user = type(o.user) == "table" and o.user or {},
        state_dir = o.state_dir,
    }
    M.cache = {}
    M.described = false
    return M.current
end

--- Temporarily overlay a project's `abi:` (and optional `toolchain:`) block on
--- top of the active CLI/user configuration, returning a snapshot that can be
--- passed back to `M.restore(snap)`.
function M.with_project_abi(projAbi, projTc)
    local prev = M.current and util.deepcopy(M.current) or nil
    local cur = M.active()
    local nextCfg = util.deepcopy(cur)
    if type(projAbi) == "table" then
        nextCfg.project_abi = util.deepcopy(projAbi)
    end
    if type(projTc) == "table" then
        for k, v in pairs(projTc) do
            if nextCfg.project[k] == nil then
                nextCfg.project[k] = v
            end
        end
    end
    M.current = nextCfg
    M.cache = {}
    return prev
end

function M.restore(snap)
    M.current = snap
    M.cache = {}
end

local function abi_opt(name, envName)
    local c = M.active()
    if c.cli[name] ~= nil and tostring(c.cli[name]) ~= "" then return c.cli[name] end
    if c.triplet_cli and c.triplet and c.triplet[name] ~= nil and tostring(c.triplet[name]) ~= "" then
        return c.triplet[name]
    end
    if c.project_abi and c.project_abi[name] ~= nil and tostring(c.project_abi[name]) ~= "" then
        return c.project_abi[name]
    end
    if c.project and c.project[name] ~= nil and tostring(c.project[name]) ~= "" then
        return c.project[name]
    end
    if not c.triplet_cli and c.triplet and c.triplet[name] ~= nil and tostring(c.triplet[name]) ~= "" then
        return c.triplet[name]
    end
    if c.user and c.user[name] ~= nil and tostring(c.user[name]) ~= "" then
        return c.user[name]
    end
    if envName then
        local ev = getenv(envName)
        if ev ~= "" then return ev end
    end
    return nil
end

--- Return the normalized `AbiProfile` for the active toolchain configuration.
function M.abi_profile(hostFacts)
    if M.cache.abi_profile and not hostFacts then
        return M.cache.abi_profile
    end
    local abiMod = require("gcpkg.abi")
    local hf = hostFacts
    if not hf then
        local okHf, hfMod = pcall(require, "gcpkg.host_facts")
        if okHf then
            hf = hfMod.collect({ skip_gpu = true })
        end
    end
    local raw = {
        os = M.target_os(),
        arch = M.target_arch(),
        libc = abi_opt("libc", "GCPKG_LIBC"),
        libc_version = abi_opt("libc_version", "GCPKG_LIBC_VERSION"),
        cxx_stdlib = abi_opt("cxx_stdlib", "GCPKG_CXX_STDLIB") or abi_opt("stdlib", nil),
        cxx11_abi = abi_opt("cxx11_abi", "GCPKG_CXX11_ABI"),
        isa = abi_opt("isa", "GCPKG_ISA") or abi_opt("cpu_isa", nil),
        gpu_arch = abi_opt("gpu_arch", "GCPKG_GPU_ARCH"),
        numa = abi_opt("numa", "GCPKG_NUMA"),
        backend = abi_opt("abi_backend", "GCPKG_ABI_BACKEND") or abi_opt("backend", nil),
    }
    -- Infer musl from explicit cross triple like `x86_64-linux-musl`
    if not raw.libc then
        local tgt = M.target()
        if tgt and tgt:lower():find("musl", 1, true) then
            raw.libc = "musl"
        end
    end
    local prof = abiMod.normalize(raw, hf)
    if not hostFacts then
        M.cache.abi_profile = prof
    end
    return prof
end

--- Compute Zig `-target` string when Zig hermetic libc backend is active.
function M.zig_target()
    local prof = M.abi_profile()
    if prof.backend ~= "zig" then return nil end
    local zArch = prof.arch
    if zArch == "amd64" then zArch = "x86_64" end
    if zArch == "arm64" then zArch = "aarch64" end
    if prof.os == "linux" then
        if prof.libc == "musl" then
            return zArch .. "-linux-musl"
        end
        local base = zArch .. "-linux-gnu"
        if prof.libc_version and prof.libc_version ~= "" then
            return base .. "." .. prof.libc_version
        end
        return base
    elseif prof.os == "darwin" then
        return zArch .. "-macos"
    elseif prof.os == "windows" then
        return zArch .. "-windows-gnu"
    end
    return zArch .. "-" .. prof.os
end

function M.active()
    return M.current or M.configure({})
end

function M.reset()
    M.current = nil
    M.cache = {}
    M.described = false
end

function M.target()
    return option("target", { "GCPKG_TARGET", "GCPKG_TRIPLE" }, "triple")
end

function M.sysroot()
    return option("sysroot", { "GCPKG_SYSROOT" })
end

function M.is_cross()
    local t = M.target()
    return t ~= nil and t ~= M.host_triple()
end

function M.target_arch()
    if M.is_cross() then return M.parse_target(M.target()).arch end
    return gcpkg.sys.arch()
end

function M.target_os()
    if M.is_cross() then return M.parse_target(M.target()).system end
    return M.normalize_platform()
end

function M.target_triplet()
    return M.target() or M.host_triple()
end

function M.cross_prefix()
    local explicit = option("cross_prefix", { "GCPKG_CROSS_PREFIX" })
    if explicit then return explicit end
    if M.is_cross() then return M.target() .. "-" end
    return nil
end

function M.llvm_home()
    return option("llvm_home", { "GCPKG_LLVM_HOME", "LLVM_HOME", "LLVM_ROOT" })
end

-- Installed LLVM roots are the preferred place to find versioned clang pairs
-- even when apt.llvm.org did not add unversioned clang/clang++ to PATH.
function M.llvm_roots()
    if M.cache.llvm_roots then return M.cache.llvm_roots end
    local out, seen = {}, {}
    local function add(root)
        if type(root) == "string" and root ~= "" and not seen[root] then
            seen[root] = true
            out[#out + 1] = root
        end
    end
    add(M.llvm_home())
    local scanned = {}
    for _, base in ipairs({ "/usr/lib", "/usr/local", "/opt" }) do
        local ok, entries = pcall(fs.listdir, base)
        if ok and type(entries) == "table" then
            for _, entry in ipairs(entries) do
                local lower = tostring(entry):lower()
                if lower:match("^llvm%-?(%d*)$") then
                    local root = util.join(base, entry)
                    if fs.isfile(util.join(root, "bin", "clang")) or
                       fs.isfile(util.join(root, "bin", "clang++")) then
                        local version = tonumber(lower:match("^llvm%-?(%d+)$")) or 0
                        scanned[#scanned + 1] = { root = root, version = version }
                    end
                end
            end
        end
    end
    table.sort(scanned, function(a, b)
        if a.version ~= b.version then return a.version > b.version end
        return a.root < b.root
    end)
    for _, item in ipairs(scanned) do add(item.root) end
    M.cache.llvm_roots = out
    return out
end

function M.llvm_dirs()
    local out = {}
    for _, root in ipairs(M.llvm_roots()) do
        out[#out + 1] = util.join(root, "bin")
    end
    return out
end

local function is_wrapper(value)
    value = tostring(value or "")
    if value == "" or value == "cc" or value == "c++" then return true end
    if value:find("gcpkg-intercept", 1, true) then return true end
    local base = basename(value):lower():gsub("%.exe$", "")
    return base == "cc" or base == "c++"
end

local function implicit_default(value, defaults)
    local base = basename(value):lower():gsub("%.exe$", "")
    for _, rejected in ipairs(defaults.reject) do
        if base == rejected or base == rejected:gsub("%.exe$", "") then
            return true
        end
    end
    return false
end

local function configured_compiler(kind, defaults)
    local c = M.active()
    local list = {}
    push(list, c.cli[kind])
    if c.triplet_cli and c.triplet then push(list, c.triplet[kind]) end
    push(list, c.project[kind])
    if not c.triplet_cli and c.triplet then push(list, c.triplet[kind]) end
    push(list, c.user[kind])
    push(list, getenv(kind == "cxx" and "GCPKG_CXX" or "GCPKG_CC"))
    local envValue = getenv(kind == "cxx" and "CXX" or "CC")
    -- Visual Studio / distro defaults (cl.exe, gcc, cc, c++) are not a user
    -- choice: never let them become gcpkg's implicit compiler.
    if envValue ~= "" and not is_wrapper(envValue) and
       not implicit_default(envValue, defaults) then
        push(list, envValue)
    end
    local value = firstIn(list)
    if value and is_wrapper(value) then return nil end
    return value
end

-- Peek without scanning PATH: enough to decide which cross flags to emit.
local function peek_compiler(kind)
    local defaults = M.platform_defaults()
    return configured_compiler(kind, defaults) or
           (kind == "cxx" and "clang++" or "clang")
end

local function scan_compilers(extraDirs)
    local dirs, seenDir = {}, {}
    local function addDir(dir)
        if dir and dir ~= "" and not seenDir[dir] then
            seenDir[dir] = true
            dirs[#dirs + 1] = dir
        end
    end
    for _, d in ipairs(extraDirs or {}) do addDir(d) end
    -- Accept both POSIX ':' and Windows ';' PATH separators for static analysis.
    for d in tostring(firstIn({ getenv("PATH"), "/usr/bin:/bin" }) or ""):gmatch("[^:;]+") do
        addDir(d)
    end
    local cc, cxx, cxxRank = {}, {}, {}
    -- clang++ is the preferred C++ driver, clang-cpp next, and clang-cl is a
    -- valid MSVC-style driver/fallback for both languages. A versioned
    -- clang-cl-N + clang-cpp-N pair must still be matched deterministically.
    local function setCxx(v, full, rank)
        if cxx[v] == nil or (cxxRank[v] or 0) < rank then
            cxx[v] = full
            cxxRank[v] = rank
        end
    end
    local function record(entry, dir)
        local name = tostring(entry):lower():gsub("%.exe$", "")
        -- Fast prefix filter BEFORE stat(): avoids 10,000+ slow cross-VM 9p
        -- stat() calls on /mnt/c/Windows/System32 in WSL PATH.
        if name:sub(1, 5) ~= "clang" then return end
        local v, cxxRankVal
        if name == "clang" then
            v = 0
        elseif name:match("^clang%-(%d+)$") then
            v = tonumber(name:match("^clang%-(%d+)$"))
        elseif name == "clang-cl" then
            v = 0; cxxRankVal = 1
        elseif name:match("^clang%-cl%-(%d+)$") then
            v = tonumber(name:match("^clang%-cl%-(%d+)$")); cxxRankVal = 1
        elseif name == "clang-cpp" then
            v = 0; cxxRankVal = 2
        elseif name:match("^clang%-cpp%-(%d+)$") then
            v = tonumber(name:match("^clang%-cpp%-(%d+)$")); cxxRankVal = 2
        elseif name == "clang++" then
            v = 0; cxxRankVal = 3
        elseif name:match("^clang%+%+%-(%d+)$") then
            v = tonumber(name:match("^clang%+%+%-(%d+)$")); cxxRankVal = 3
        else
            return
        end
        local full = util.join(dir, entry)
        if not fs.isfile(full) then return end
        if cxxRankVal then
            setCxx(v, full, cxxRankVal)
            if name == "clang-cl" or name:match("^clang%-cl%-(%d+)$") then
                if cc[v] == nil then cc[v] = full end
            end
            return
        end
        if v ~= nil and cc[v] == nil then cc[v] = full end
    end
    for _, dir in ipairs(dirs) do
        -- On Linux/WSL, skip Windows /mnt/<drive>/... PATH entries unless no
        -- native Linux clang exists (avoids slow 9p readdir of System32).
        if not dir:match("^/mnt/[a-zA-Z]/") then
            local ok, entries = pcall(fs.listdir, dir)
            if ok and type(entries) == "table" then
                for _, entry in ipairs(entries) do record(entry, dir) end
            end
        end
    end
    if next(cc) == nil and next(cxx) == nil then
        for _, dir in ipairs(dirs) do
            if dir:match("^/mnt/[a-zA-Z]/") then
                local ok, entries = pcall(fs.listdir, dir)
                if ok and type(entries) == "table" then
                    for _, entry in ipairs(entries) do record(entry, dir) end
                end
            end
        end
    end
    return cc, cxx
end

-- Pure PATH lookup: resolving a compiler must not spawn a child process,
-- because exec.capture/exec.run call toolchain.env() -> flags() -> compiler().
local function path_has_program(name)
    if type(name) ~= "string" or name == "" then return false end
    if name:find("/") or name:find("\\", 1, true) then return fs.isfile(name) end
    local path = getenv("PATH")
    if path == "" then path = "/usr/bin:/bin" end
    for dir in path:gmatch("[^:;]+") do
        if fs.isfile(util.join(dir, name)) or
           fs.isfile(util.join(dir, name .. ".exe")) then
            return true
        end
    end
    return false
end

local function gcc_fallback(kind)
    if getenv("GCPKG_ALLOW_GCC_FALLBACK") ~= "1" then return nil end
    return kind == "cxx" and "g++" or "gcc"
end

local function resolve_compiler(kind)
    local defaults = M.platform_defaults()
    local explicit = configured_compiler(kind, defaults)
    if explicit then return explicit, "configured" end
    if not M.cache.scanned_cc then
        M.cache.scanned_cc, M.cache.scanned_cxx = scan_compilers(M.llvm_dirs())
    end
    local cc, cxx = M.cache.scanned_cc, M.cache.scanned_cxx
    local ccVersions, cxxVersions = util.keys(cc), util.keys(cxx)
    table.sort(ccVersions, function(a, b) return a > b end)
    table.sort(cxxVersions, function(a, b) return a > b end)
    -- Prefer matching version pairs: clang-23 + clang++-23.
    for _, v in ipairs(ccVersions) do
        if cxx[v] then
            local source = v > 0 and ("clang-" .. tostring(v)) or "clang"
            return (kind == "cxx") and cxx[v] or cc[v], source
        end
    end
    -- Mismatched versions are still better than no clang; warn once.
    local candidate = (kind == "cxx") and
                      (cxx[cxxVersions[1]] or cxx[0]) or
                      (cc[ccVersions[1]] or cc[0])
    if candidate then
        if not M.cache.mismatchWarn and gcpkg.log and gcpkg.log.warn then
            gcpkg.log.warn("  versioned clang pair mismatch; using " .. candidate)
            M.cache.mismatchWarn = true
        end
        return candidate, "clang (version mismatch)"
    end
    local fallback = gcc_fallback(kind)
    if fallback then return fallback, "gcc (GCPKG_ALLOW_GCC_FALLBACK=1)" end
    error("no clang compiler found for " .. kind ..
          " (looked for clang[-N] / clang++[-N] in PATH, $GCPKG_LLVM_HOME/bin " ..
          "and /usr/lib/llvm-*/bin).\n" ..
          "  Install LLVM, e.g. Linux: wget https://apt.llvm.org/llvm.sh && " ..
          "chmod +x llvm.sh && sudo ./llvm.sh <version>\n" ..
          "  Or set --cc/--cxx, GCPKG_CC/GCPKG_CXX, compiler.cc/cxx in " ..
          "gcpkg.yaml, or use `gcpkg llvm use DIR`.\n" ..
          "  gcc/MSVC is never the default; GCPKG_ALLOW_GCC_FALLBACK=1 " ..
          "opts in to gcc explicitly.")
end

function M.compiler(kind)
    kind = (kind == "cxx") and "cxx" or "cc"
    M.cache = M.cache or {}
    if M.cache[kind] then return M.cache[kind] end
    local value, source = resolve_compiler(kind)
    -- For cross builds with an explicitly chosen gcc family, prefer a
    -- triplet-prefixed cross compiler when one exists.
    if M.is_cross() and M.family(value) == "gcc" then
        local prefix = M.cross_prefix()
        if prefix then
            local name = basename(value):gsub("^.*%-", "")
            local crossName = prefix .. name
            if path_has_program(crossName) then
                value = crossName
                source = "cross-" .. source
            end
        end
    end
    M.cache[kind] = value
    M.cache[kind .. "_source"] = source
    return value
end

function M.compiler_source(kind)
    kind = (kind == "cxx") and "cxx" or "cc"
    local ok = pcall(M.compiler, kind)
    if not ok then return "unresolved" end
    return M.cache[kind .. "_source"] or "configured"
end

function M.compiler_for_files(kind)
    kind = (kind == "cxx") and "cxx" or "cc"
    local ok, value = pcall(M.compiler, kind)
    if ok and value and value ~= "" then return value end
    return kind == "cxx" and "clang++" or "clang"
end

function M.family(value)
    value = basename(value):lower():gsub("%.exe$", "")
    if value:find("clang", 1, true) or value:find("zig", 1, true) then return "clang" end
    if value:find("gcc", 1, true) or value:find("g++", 1, true) or
       value == "cc" or value == "c++" then return "gcc" end
    return "unknown"
end

--- Return the active compiler ABI family (`"clang"` or `"gcc"`).
--- Clang is always the 1st-class default unless GCC was explicitly configured.
function M.active_compiler_family()
    local prof = M.abi_profile()
    if prof and prof.backend == "gcc" then return "gcc" end
    if prof and (prof.backend == "clang" or prof.backend == "zig") then
        local ok, cc = pcall(M.compiler, "cc")
        if ok and cc and M.family(cc) == "gcc" then
            return "gcc"
        end
        return "clang"
    end
    local ok, cc = pcall(M.compiler, "cc")
    if ok and cc then
        local fam = M.family(cc)
        if fam == "gcc" or fam == "clang" then return fam end
    end
    return "clang"
end

--- Locate GCC (`gcc` / `g++`) explicitly for ports marked `compiler_policy = "gcc-only"`.
--- Never used as default for regular ports (Clang remains 1st-class citizen).
function M.find_gcc(kind)
    kind = (kind == "cxx") and "cxx" or "cc"
    local names = (kind == "cxx")
        and { "g++", "g++-14", "g++-13", "g++-12", "g++-11" }
        or  { "gcc", "gcc-14", "gcc-13", "gcc-12", "gcc-11" }
    -- 1. Check store-managed gcc port first if installed
    local okStore, storeRoot = pcall(function() return paths.store_root() end)
    if okStore and storeRoot and storeRoot ~= "" then
        local pkgDir = util.join(storeRoot, "pkg")
        if fs.isdir(pkgDir) then
            for _, entry in ipairs(fs.listdir(pkgDir) or {}) do
                if entry:match("^gcc") then
                    for _, n in ipairs(names) do
                        local cand = util.join(pkgDir, entry, "bin", n)
                        if fs.isfile(cand) then return cand end
                    end
                end
            end
        end
    end
    -- 2. Search PATH
    local pathEnv = getenv("PATH")
    for dir in pathEnv:gmatch("[^:;]+") do
        for _, n in ipairs(names) do
            local cand = util.join(dir, n)
            if fs.isfile(cand) then return cand end
        end
    end
    error("gcpkg: gcc-only port requires '" .. names[1] .. "', but no GCC compiler was found in $GCPKG_STORE or PATH", 0)
end

local function explicit_linker()
    return option("ld", { "GCPKG_LD", "GCPKG_LINKER" }, "linker")
end

-- Resolve the active linker. Default #1 priority is lld (store -> selected LLVM
-- root -> PATH ld.lld[-N] / lld), falling back to system ld only if lld is
-- unavailable.
local function resolve_linker()
    local explicit = explicit_linker()
    if explicit then return explicit, "configured" end

    -- 1. Store-managed lld / llvm tool port (highest priority when installed)
    local okStore, storeRoot = pcall(function() return paths.store_root() end)
    if okStore and storeRoot and storeRoot ~= "" then
        local pkgDir = util.join(storeRoot, "pkg")
        if fs.isdir(pkgDir) then
            local entries = fs.listdir(pkgDir) or {}
            table.sort(entries, function(a, b) return a > b end)
            for _, entry in ipairs(entries) do
                if entry:match("^lld%-") or entry == "lld" or entry:match("^llvm%-") or entry == "llvm" then
                    for _, b in ipairs({ "ld.lld", "lld" }) do
                        local cand = util.join(pkgDir, entry, "bin", b)
                        if fs.isfile(cand) then return cand, "store:" .. entry end
                    end
                end
            end
        end
    end

    -- 2. Sibling of the resolved clang binary / discovered LLVM roots
    local okCc, ccPath = pcall(M.compiler, "cc")
    if okCc and type(ccPath) == "string" and (ccPath:find("/") or ccPath:find("\\", 1, true)) then
        local sib = util.join(util.dirname(ccPath), "ld.lld")
        if fs.isfile(sib) then return sib, "lld" end
    end
    for _, dir in ipairs(M.llvm_dirs()) do
        local cand = util.join(dir, "ld.lld")
        if fs.isfile(cand) then return cand, "lld" end
    end

    -- 3. PATH scan for ld.lld, ld.lld-<N>, lld (prefer highest version)
    local bestVer, bestPath = -1, nil
    local pathEnv = getenv("PATH")
    if pathEnv == "" then pathEnv = "/usr/bin:/bin" end
    for dir in pathEnv:gmatch("[^:;]+") do
        if not dir:match("^/mnt/[a-zA-Z]/") then
            local ok, entries = pcall(fs.listdir, dir)
            if ok and type(entries) == "table" then
                for _, entry in ipairs(entries) do
                    local name = tostring(entry):lower():gsub("%.exe$", "")
                    if name == "ld.lld" then
                        local full = util.join(dir, entry)
                        if fs.isfile(full) and bestVer < 0 then
                            bestVer, bestPath = 0, full
                        end
                    elseif name:match("^ld%.lld%-(%d+)$") then
                        local v = tonumber(name:match("^ld%.lld%-(%d+)$")) or 0
                        local full = util.join(dir, entry)
                        if fs.isfile(full) and v > bestVer then
                            bestVer, bestPath = v, full
                        end
                    end
                end
            end
        end
    end
    if bestPath then
        local src = bestVer > 0 and ("lld-" .. tostring(bestVer)) or "lld"
        return bestPath, src
    end

    -- 4. Fallback to host ld only when lld is absent
    return "ld", "fallback:ld"
end

function M.linker()
    M.cache = M.cache or {}
    if M.cache.ld then return M.cache.ld end
    local value, source = resolve_linker()
    M.cache.ld = value
    M.cache.ld_source = source
    return value
end

function M.linker_source()
    local ok = pcall(M.linker)
    if not ok then return "unresolved" end
    return M.cache.ld_source or "configured"
end

-- Resolve a companion binutils tool (`ar`, `ranlib`, `nm`, `strip`, `objdump`).
-- Prefers target-prefixed cross binutils when cross-compiling, then LLVM's
-- `llvm-<name>` alongside the active Clang toolchain, falling back to `<name>`.
function M.bintool(name)
    if M.is_cross() then
        local prefix = M.cross_prefix()
        if prefix and prefix ~= "" and path_has_program(prefix .. name) then
            return prefix .. name
        end
    end
    local okCc, ccPath = pcall(M.compiler, "cc")
    if okCc and ccPath and M.family(ccPath) == "clang" then
        local llvmTool = "llvm-" .. name
        if ccPath:find("/") or ccPath:find("\\", 1, true) then
            local cand = util.join(util.dirname(ccPath), llvmTool)
            if fs.isfile(cand) then return cand end
        end
        for _, dir in ipairs(M.llvm_dirs()) do
            local cand = util.join(dir, llvmTool)
            if fs.isfile(cand) then return cand end
        end
        if path_has_program(llvmTool) then return llvmTool end
    end
    return name
end

-- Driver link-stage flags (e.g. -fuse-ld=lld). Never pass to compile-only -c
-- invocations; inject only into link commands (LDFLAGS, CMAKE_*_LINKER_FLAGS,
-- Meson *_link_args, cc.link).
function M.linker_flags()
    local ld = M.linker()
    local src = M.linker_source()
    if not ld or ld == "" then return {} end
    if src == "fallback:ld" then return {} end

    local base = basename(ld):lower():gsub("%.exe$", "")
    if base == "ld" or base == "ld.bfd" or base == "bfd" then
        return src == "configured" and { "-fuse-ld=bfd" } or {}
    end
    if base == "lld" or base == "ld.lld" or base:match("^ld%.lld%-(%d+)$") then
        -- When ld.lld lives alongside the resolved clang (or is unversioned on
        -- PATH), `-fuse-ld=lld` works cleanly across clang, CMake, Meson, and
        -- libtool; otherwise pass the exact absolute path so clang finds it.
        local okCc, ccPath = pcall(M.compiler, "cc")
        if okCc and type(ccPath) == "string" and
           util.dirname(ccPath) == util.dirname(ld) and base == "ld.lld" then
            return { "-fuse-ld=lld" }
        end
        if ld:find("/") or ld:find("\\", 1, true) then
            return { "-fuse-ld=" .. ld }
        end
        return { "-fuse-ld=lld" }
    end
    return { "-fuse-ld=" .. ld }
end

-- Flags every compiler invocation needs for the selected target. Use the
-- ACTUAL resolved compiler family: with GCPKG_ALLOW_GCC_FALLBACK=1 a missing
-- clang resolves to gcc, which must not receive clang's --target option.
-- compiler() is pure filesystem/PATH scanning now, so this cannot recurse into
-- exec.capture() even when a child process inherits toolchain.env().
local function flags_family()
    local ok, value = pcall(M.compiler, "cc")
    if ok and value and value ~= "" then
        local resolved = M.family(value)
        if resolved ~= "unknown" then return resolved end
    end
    return M.family(peek_compiler("cc"))
end

function M.flags()
    local out = {}
    if M.is_cross() then
        local family = flags_family()
        if family == "clang" or family == "unknown" then
            out[#out + 1] = "--target=" .. M.target()
        end
        local sysroot = M.sysroot()
        if sysroot then out[#out + 1] = "--sysroot=" .. sysroot end
    end
    local abiMod = require("gcpkg.abi")
    local prof = M.abi_profile()
    local isaFlag = abiMod.isa_compiler_flag(prof.isa, prof.arch)
    if isaFlag then
        out[#out + 1] = isaFlag
    end
    return out
end

--- C++-only ABI flags (NEVER emitted into CFLAGS so C compilers stay clean).
function M.cxx_abi_flags()
    local out = {}
    local prof = M.abi_profile()
    if prof.cxx_stdlib == "libc++" then
        out[#out + 1] = "-stdlib=libc++"
    elseif prof.cxx_stdlib == "libstdc++" then
        if prof.cxx11_abi == 0 then
            out[#out + 1] = "-D_GLIBCXX_USE_CXX11_ABI=0"
        end
    end
    return out
end

--- Link-time ABI flags (e.g. `-stdlib=libc++` when linking with clang++).
function M.abi_link_flags()
    local out = {}
    local prof = M.abi_profile()
    if prof.cxx_stdlib == "libc++" then
        out[#out + 1] = "-stdlib=libc++"
    end
    return out
end

local function append_flags(base, key, flags)
    local prev = (type(base) == "table" and base[key]) or getenv(key) or ""
    local out = tostring(prev)
    for _, flag in ipairs(flags) do
        if not out:find(flag, 1, true) then
            out = trim(out .. (out ~= "" and " " or "") .. flag)
        end
    end
    return out
end

-- Extra environment for build hooks / project builds. Does NOT set CC/CXX:
-- those stay pointed at gcpkg-intercept wrappers.
-- Optional `opts.compiler_family == "gcc"` adapts flags for `gcc-only` ports
-- (omitting Clang-only `-stdlib=libc++` and Clang-only `-fuse-ld=lld`).
function M.env(base, opts)
    base = base or {}
    opts = opts or {}
    local isGccBuild = (opts.compiler_family == "gcc")
    local e = {}
    local chainload = getenv("GCPKG_CHAINLOAD_TOOLCHAIN_FILE")
    if chainload ~= "" then e.GCPKG_CHAINLOAD_TOOLCHAIN_FILE = chainload end
    local flags = M.flags()
    local cxxAbiFlags = isGccBuild and {} or M.cxx_abi_flags()
    if isGccBuild then
        local prof = M.abi_profile()
        if prof.cxx11_abi == 0 then
            cxxAbiFlags[#cxxAbiFlags + 1] = "-D_GLIBCXX_USE_CXX11_ABI=0"
        end
    end
    local abiLdFlags = isGccBuild and {} or M.abi_link_flags()
    local ldFlags = isGccBuild and {} or M.linker_flags()
    if #flags > 0 then
        local text = table.concat(flags, " ")
        e.CFLAGS = append_flags(base, "CFLAGS", flags)
        e.CXXFLAGS = append_flags(base, "CXXFLAGS", flags)
        e.LDFLAGS = append_flags(base, "LDFLAGS", flags)
        -- gcpkg-intercept injects these into every real compiler argv, so
        -- compile_commands.json / clangd see the cross/ISA target too.
        e.GCPKG_COMPILER_FLAGS = text
    end
    if #cxxAbiFlags > 0 then
        e.CXXFLAGS = append_flags({ CXXFLAGS = e.CXXFLAGS or (type(base) == "table" and base.CXXFLAGS) or getenv("CXXFLAGS") }, "CXXFLAGS", cxxAbiFlags)
    end
    if #abiLdFlags > 0 then
        e.LDFLAGS = append_flags({ LDFLAGS = e.LDFLAGS or (type(base) == "table" and base.LDFLAGS) or getenv("LDFLAGS") }, "LDFLAGS", abiLdFlags)
    end
    local zigTgt = M.zig_target()
    if zigTgt then
        e.GCPKG_ZIG_TARGET = zigTgt
    end
    if #ldFlags > 0 then
        local curLd = e.LDFLAGS or (type(base) == "table" and base.LDFLAGS) or getenv("LDFLAGS") or ""
        if not tostring(curLd):find("-fuse-ld=", 1, true) then
            e.LDFLAGS = append_flags({ LDFLAGS = curLd }, "LDFLAGS", ldFlags)
        end
    end
    local okLd, resolvedLd = pcall(M.linker)
    if okLd and resolvedLd and resolvedLd ~= "" then
        e.GCPKG_LINKER = resolvedLd
    end
    if M.is_cross() then
        local target = M.target()
        e.GCPKG_TARGET_TRIPLE = target
        e.GCPKG_TARGET_TRIPLET = target
        local prefix = M.cross_prefix()
        if prefix then e.GCPKG_CROSS_PREFIX = prefix end
        e.GCPKG_CMAKE_CROSS_FILE = M.cmake_toolchain_path()
        e.GCPKG_MESON_CROSS_FILE = M.meson_cross_path()
        local sysroot = M.sysroot()
        if sysroot then
            e.GCPKG_SYSROOT = sysroot
            e.PKG_CONFIG_SYSROOT_DIR = sysroot
            local dirs = { util.join(sysroot, "usr", "lib", "pkgconfig"),
                           util.join(sysroot, "usr", "share", "pkgconfig") }
            local prev = (type(base) == "table" and base.PKG_CONFIG_LIBDIR) or
                         getenv("PKG_CONFIG_LIBDIR") or ""
            e.PKG_CONFIG_LIBDIR = trim((prev ~= "" and prev .. ":" or "") ..
                                       table.concat(dirs, ":"))
        end
    end
    local home = M.llvm_home()
    if home then e.GCPKG_LLVM_HOME = home end
    return e
end

local function cmakeQuote(s)
    return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"')
end

local function mesonQuote(s)
    return "'" .. tostring(s or ""):gsub("\\", "\\\\"):gsub("'", "\\'") .. "'"
end

local function safeStem(triple)
    return (tostring(triple):gsub("[^%w%.%-]", "_"))
end

function M.cmake_toolchain_path()
    if not M.is_cross() then return nil end
    return util.join(state_dir(), "toolchain-" .. safeStem(M.target()) .. ".cmake")
end

function M.meson_cross_path()
    if not M.is_cross() then return nil end
    return util.join(state_dir(), "meson-" .. safeStem(M.target()) .. ".ini")
end

function M.cmake_lines(opts)
    if not M.is_cross() then return {} end
    opts = opts or {}
    local info = M.parse_target(M.target())
    local cc = M.compiler_for_files("cc")
    local cxx = M.compiler_for_files("cxx")
    local flagText = table.concat(M.flags(), " ")
    -- Inside a gcpkg build, CC/CXX are gcpkg-intercept symlinks and
    -- GCPKG_*_REAL points at the selected clang. Prefer that pair so CMake's
    -- compiler probes still contribute JSONL/compdb entries; outside gcpkg,
    -- use the resolved clang path directly (never cc/c++/gcc/MSVC).
    local function compilerLines(var, envName, realEnvName, value)
        local fixed = "set(" .. var .. " \"" .. cmakeQuote(value) .. "\")"
        if not opts.compiler_from_env then return { fixed } end
        return {
            "if(NOT \"$ENV{" .. envName .. "}\" STREQUAL \"\" AND " ..
                "NOT \"$ENV{" .. realEnvName .. "}\" STREQUAL \"\")",
            "  set(" .. var .. " \"$ENV{" .. envName .. "}\")",
            "else()",
            "  " .. fixed,
            "endif()",
        }
    end
    local lines = {
        "set(GCPKG_TARGET_TRIPLE \"" .. cmakeQuote(info.triple) .. "\")",
        "set(CMAKE_SYSTEM_NAME \"" .. cmakeQuote(info.cmake_system) .. "\")",
        "set(CMAKE_SYSTEM_PROCESSOR \"" .. cmakeQuote(info.cpu) .. "\")",
    }
    if info.system == "android" then
        local abis = { aarch64 = "arm64-v8a", arm64 = "arm64-v8a",
                       x86_64 = "x86_64", x86 = "x86" }
        local abi = abis[info.arch]
        if not abi then error("unsupported Android target architecture: " .. info.arch) end
        local api = info.android_api or 21
        lines[#lines + 1] = "set(CMAKE_SYSTEM_VERSION \"" .. tostring(api) .. "\")"
        lines[#lines + 1] = "set(CMAKE_ANDROID_API \"" .. tostring(api) .. "\")"
        lines[#lines + 1] = "set(CMAKE_ANDROID_ARCH_ABI \"" .. abi .. "\")"
        lines[#lines + 1] = "set(ANDROID_PLATFORM \"android-" .. tostring(api) .. "\")"
        lines[#lines + 1] = "set(ANDROID_ABI \"" .. abi .. "\")"
    end
    for _, line in ipairs(compilerLines("CMAKE_C_COMPILER", "CC",
                                        "GCPKG_CC_REAL", cc)) do
        lines[#lines + 1] = line
    end
    for _, line in ipairs(compilerLines("CMAKE_CXX_COMPILER", "CXX",
                                        "GCPKG_CXX_REAL", cxx)) do
        lines[#lines + 1] = line
    end
    if M.family(cc) == "clang" then
        lines[#lines + 1] = "set(CMAKE_C_COMPILER_TARGET \"" ..
                            cmakeQuote(info.triple) .. "\")"
    end
    if M.family(cxx) == "clang" then
        lines[#lines + 1] = "set(CMAKE_CXX_COMPILER_TARGET \"" ..
                            cmakeQuote(info.triple) .. "\")"
    end
    local sysroot = M.sysroot()
    if sysroot then
        lines[#lines + 1] = "set(CMAKE_SYSROOT \"" .. cmakeQuote(sysroot) .. "\")"
        lines[#lines + 1] = "set(CMAKE_FIND_ROOT_PATH \"" .. cmakeQuote(sysroot) .. "\")"
        lines[#lines + 1] = "set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)"
        lines[#lines + 1] = "set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)"
        lines[#lines + 1] = "set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)"
        lines[#lines + 1] = "set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)"
    end
    local cxxAbiFlags = M.cxx_abi_flags()
    local cxxFlagText = trim(flagText .. (#cxxAbiFlags > 0 and (" " .. table.concat(cxxAbiFlags, " ")) or ""))
    local ldParts = {}
    if flagText ~= "" then ldParts[#ldParts + 1] = flagText end
    for _, lf in ipairs(M.linker_flags()) do ldParts[#ldParts + 1] = lf end
    for _, lf in ipairs(M.abi_link_flags()) do ldParts[#ldParts + 1] = lf end
    local linkFlagText = trim(table.concat(ldParts, " "))
    lines[#lines + 1] = "set(CMAKE_C_FLAGS_INIT \"" .. cmakeQuote(flagText) .. "\")"
    lines[#lines + 1] = "set(CMAKE_CXX_FLAGS_INIT \"" .. cmakeQuote(cxxFlagText) .. "\")"
    lines[#lines + 1] = "set(CMAKE_EXE_LINKER_FLAGS_INIT \"" .. cmakeQuote(linkFlagText) .. "\")"
    lines[#lines + 1] = "set(CMAKE_SHARED_LINKER_FLAGS_INIT \"" .. cmakeQuote(linkFlagText) .. "\")"
    lines[#lines + 1] = "set(CMAKE_MODULE_LINKER_FLAGS_INIT \"" .. cmakeQuote(linkFlagText) .. "\")"
    local chainloads = type(opts.chainload) == "table" and opts.chainload or
                       { opts.chainload }
    local seen = {}
    for _, path in ipairs(chainloads) do
        path = nonempty(path)
        if path and path ~= opts.path and not seen[path] then
            seen[path] = true
            lines[#lines + 1] = "if(EXISTS \"" .. cmakeQuote(path) .. "\")"
            lines[#lines + 1] = "  include(\"" .. cmakeQuote(path) .. "\")"
            lines[#lines + 1] = "endif()"
        end
    end
    return lines
end

function M.cmake_file(path, opts)
    fs.mkdirs(util.dirname(path))
    fs.write(path, "# Generated by gcpkg cross toolchain. Do not edit.\n" ..
             table.concat(M.cmake_lines(opts or {}), "\n") .. "\n")
    return path
end

function M.cmake_args(opts)
    if not M.is_cross() then return {} end
    opts = opts or {}
    local path = opts.path or M.cmake_toolchain_path()
    -- Files written for real builds prefer the interceptor CC/CXX environment;
    -- callers can opt out with compiler_from_env=false for a standalone file.
    local fileOpts = util.merge({ compiler_from_env = true }, opts, { path = path })
    M.cmake_file(path, fileOpts)
    return { "-DCMAKE_TOOLCHAIN_FILE=" .. path }
end

function M.meson_lines()
    if not M.is_cross() then
        return { "# Generated by gcpkg -- no cross build selected." }
    end
    local info = M.parse_target(M.target())
    local flags = M.flags()
    local cList, cxxList, linkList = {}, {}, {}
    for _, flag in ipairs(flags) do
        cList[#cList + 1] = mesonQuote(flag)
        cxxList[#cxxList + 1] = mesonQuote(flag)
        linkList[#linkList + 1] = mesonQuote(flag)
    end
    for _, flag in ipairs(M.cxx_abi_flags()) do
        cxxList[#cxxList + 1] = mesonQuote(flag)
    end
    for _, flag in ipairs(M.linker_flags()) do
        linkList[#linkList + 1] = mesonQuote(flag)
    end
    for _, flag in ipairs(M.abi_link_flags()) do
        linkList[#linkList + 1] = mesonQuote(flag)
    end
    local cFlagText = "[" .. table.concat(cList, ", ") .. "]"
    local cxxFlagText = "[" .. table.concat(cxxList, ", ") .. "]"
    local linkFlagText = "[" .. table.concat(linkList, ", ") .. "]"
    local prefix = M.cross_prefix()
    local pkgcfg = (prefix and prefix ~= "" and path_has_program(prefix .. "pkg-config"))
                   and (prefix .. "pkg-config") or "pkg-config"
    local lines = {
        "[binaries]",
        "c = " .. mesonQuote(M.compiler_for_files("cc")),
        "cpp = " .. mesonQuote(M.compiler_for_files("cxx")),
        "ar = " .. mesonQuote(M.bintool("ar")),
        "strip = " .. mesonQuote(M.bintool("strip")),
        "pkgconfig = " .. mesonQuote(pkgcfg),
        "[built-in options]",
        "c_args = " .. cFlagText,
        "cpp_args = " .. cxxFlagText,
        "c_link_args = " .. linkFlagText,
        "cpp_link_args = " .. linkFlagText,
        "[host_machine]",
        "system = " .. mesonQuote(info.meson_system),
        "cpu_family = " .. mesonQuote(info.cpu_family),
        "cpu = " .. mesonQuote(info.cpu),
        "endian = " .. mesonQuote(info.endian),
    }
    return lines
end

function M.meson_file(path)
    fs.mkdirs(util.dirname(path))
    fs.write(path, "# Generated by gcpkg Meson cross file. Do not edit.\n" ..
             table.concat(M.meson_lines(), "\n") .. "\n")
    return path
end

function M.meson_args(opts)
    if not M.is_cross() then return {} end
    opts = opts or {}
    local path = opts.path or M.meson_cross_path()
    M.meson_file(path)
    return { "--cross-file=" .. path }
end

function M.autotools_args()
    if not M.is_cross() then return {} end
    return { "--host=" .. M.parse_target(M.target()).autotools_host,
             "--build=" .. M.host_triple() }
end

function M.validate()
    local sysroot = M.sysroot()
    if sysroot and not fs.isdir(sysroot) then
        error("cross sysroot does not exist: " .. sysroot)
    end
    return true
end

function M.fingerprint(surface)
    local ok, cc = pcall(M.compiler, "cc")
    local ok2, cxx = pcall(M.compiler, "cxx")
    local parts = {
        "platform=" .. M.platform_defaults().platform,
        "cc=" .. (ok and cc or "unresolved"),
        "cxx=" .. (ok2 and cxx or "unresolved"),
        "target=" .. (M.target() or "native"),
        "sysroot=" .. (M.sysroot() or ""),
        "prefix=" .. (M.cross_prefix() or ""),
        "llvm=" .. (M.llvm_home() or ""),
        "flags=" .. table.concat(M.flags(), " "),
    }
    local expLd = explicit_linker()
    if expLd then parts[#parts + 1] = "ld=" .. expLd end
    local abiMod = require("gcpkg.abi")
    local prof = M.abi_profile()
    local surf = surface or "cxx"
    if abiMod.short_tag(prof, surf) ~= nil then
        parts[#parts + 1] = "abi=" .. abiMod.fingerprint(prof, surf)
    end
    return table.concat(parts, "|")
end

function M.describe()
    local log = require("gcpkg.log")
    local function safe(kind)
        local ok, value = pcall(M.compiler, kind)
        return ok and value or "(no clang found; see docs/TOOLCHAIN.md)"
    end
    local function safeSource(kind)
        local ok, value = pcall(M.compiler_source, kind)
        return ok and value or "unresolved"
    end
    local okLd, ldVal = pcall(M.linker)
    log.step("toolchain:")
    log.info("  cc                  : " .. safe("cc") ..
             " [" .. safeSource("cc") .. "]")
    log.info("  cxx                 : " .. safe("cxx") ..
             " [" .. safeSource("cxx") .. "]")
    log.info("  ld                  : " .. (okLd and ldVal or "ld") ..
             " [" .. M.linker_source() .. "]")
    log.info("  default policy      : clang + lld (never gcc/MSVC); WSL == linux")
    log.info("  platform            : " .. M.normalize_platform())
    log.info("  host triple         : " .. M.host_triple())
    log.info("  target              : " .. (M.target() or "native"))
    log.info("  sysroot             : " .. (M.sysroot() or "(none)"))
    log.info("  cross               : " .. (M.is_cross() and "yes" or "no"))
    log.info("  cross prefix        : " .. (M.cross_prefix() or "(none)"))
    log.info("  compiler flags      : " ..
             (#M.flags() > 0 and table.concat(M.flags(), " ") or "(none)"))
    local prof = M.abi_profile()
    log.info("  abi profile         : libc=" .. tostring(prof.libc)
             .. (prof.libc_version and ("@" .. prof.libc_version) or "")
             .. ", cxx_stdlib=" .. tostring(prof.cxx_stdlib)
             .. ", cxx11_abi=" .. tostring(prof.cxx11_abi)
             .. ", isa=" .. tostring(prof.isa)
             .. ", backend=" .. tostring(prof.backend))
    local rootsOk, roots = pcall(M.llvm_roots)
    if not rootsOk or type(roots) ~= "table" then roots = {} end
    local shown = {}
    for i = 1, math.min(3, #roots) do shown[#shown + 1] = roots[i] end
    log.info("  llvm home           : " ..
             (M.llvm_home() or roots[1] or "(none)") ..
             (M.llvm_home() and " [configured]" or " [auto]"))
    log.info("  llvm roots          : " ..
             (#shown > 0 and table.concat(shown, ", ") or "(none)"))
    if M.is_cross() then
        local ok, args = pcall(M.cmake_args)
        if ok and args[1] then
            log.info("  cmake toolchain     : " ..
                     (args[1]:match("^%-DCMAKE_TOOLCHAIN_FILE=(.*)$") or args[1]))
        end
        local ok2, margs = pcall(M.meson_args)
        if ok2 and margs[1] then
            log.info("  meson cross file    : " ..
                     (margs[1]:match("^%-%-cross%-file=(.*)$") or margs[1]))
        end
    end
    M.described = true
end

function M.describe_once()
    if M.described then return end
    M.validate()
    -- Fail early and explain how to install/choose LLVM instead of silently
    -- falling back to gcc/MSVC.
    M.compiler("cc")
    M.compiler("cxx")
    M.describe()
end

-- Make this the single sys.compiler knob even when a module is required
-- directly by a unit-test shim rather than through lua/main.lua.
if type(gcpkg) == "table" and type(gcpkg.sys) == "table" then
    gcpkg.sys.compiler = function(kind)
        return M.compiler(kind == "cxx" and "cxx" or "cc")
    end
end

return M
