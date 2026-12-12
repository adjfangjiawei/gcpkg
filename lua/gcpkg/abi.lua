-- gcpkg.abi -- Canonical ABI profile, 4-ring dependency coupling taxonomy,
-- CPU ISA partial order, numeric libc/GLIBCXX version comparison, and the
-- 4-tier compatibility-driven migration decision engine.
--
-- Microkernel contract:
--   Contains ONLY generic ABI/compatibility mechanics. Port-specific SONAME
--   rules or hardware probes can be registered dynamically via
--   `M.register_soname_rule(...)` without editing the kernel.
local util = require("gcpkg.util")
local M = {}

--------------------------------------------------------------------------------
-- 1. Numeric version tuple comparison (avoids "2.9" > "2.17" lexicographic bugs)

function M.parse_version(v)
    if type(v) == "table" then return v end
    local s = tostring(v or "")
    local nums = {}
    for n in s:gmatch("(%d+)") do
        nums[#nums + 1] = tonumber(n) or 0
    end
    return nums
end

--- Compare numeric version tuples `a` and `b`: returns -1, 0, or 1.
function M.cmp_version(a, b)
    local va = M.parse_version(a)
    local vb = M.parse_version(b)
    local n = math.max(#va, #vb)
    for i = 1, n do
        local x = va[i] or 0
        local y = vb[i] or 0
        if x < y then return -1 end
        if x > y then return 1 end
    end
    return 0
end

function M.max_version(a, b)
    if not a or a == "" then return b end
    if not b or b == "" then return a end
    return M.cmp_version(a, b) >= 0 and a or b
end

--------------------------------------------------------------------------------
-- 2. CPU ISA microarchitecture levels & flag subset partial order

M.X86_64_LEVELS = {
    ["x86-64"]    = { rank = 1, flags = { "sse", "sse2" } },
    ["x86-64-v1"] = { rank = 1, flags = { "sse", "sse2" } },
    ["baseline"]  = { rank = 1, flags = { "sse", "sse2" } },
    ["x86-64-v2"] = { rank = 2, flags = { "sse", "sse2", "sse3", "ssse3", "sse4_1", "sse4_2", "popcnt", "cx16" } },
    ["x86-64-v3"] = { rank = 3, flags = { "sse", "sse2", "sse3", "ssse3", "sse4_1", "sse4_2", "popcnt", "cx16",
                                          "avx", "avx2", "fma", "bmi1", "bmi2", "f16c", "movbe", "abm" } },
    ["avx2"]      = { rank = 3, flags = { "sse", "sse2", "sse3", "ssse3", "sse4_1", "sse4_2", "popcnt", "cx16",
                                          "avx", "avx2", "fma", "bmi1", "bmi2", "f16c", "movbe", "abm" } },
    ["x86-64-v4"] = { rank = 4, flags = { "sse", "sse2", "sse3", "ssse3", "sse4_1", "sse4_2", "popcnt", "cx16",
                                          "avx", "avx2", "fma", "bmi1", "bmi2", "f16c", "movbe", "abm",
                                          "avx512f", "avx512bw", "avx512cd", "avx512dq", "avx512vl" } },
    ["avx512"]    = { rank = 4, flags = { "sse", "sse2", "sse3", "ssse3", "sse4_1", "sse4_2", "popcnt", "cx16",
                                          "avx", "avx2", "fma", "bmi1", "bmi2", "f16c", "movbe", "abm",
                                          "avx512f", "avx512bw", "avx512cd", "avx512dq", "avx512vl" } },
}

M.AARCH64_LEVELS = {
    ["armv8-a"]   = { rank = 1, flags = { "asimd" } },
    ["baseline"]  = { rank = 1, flags = { "asimd" } },
    ["armv8.2-a"] = { rank = 2, flags = { "asimd", "atomics", "crc32" } },
    ["armv8.4-a"] = { rank = 3, flags = { "asimd", "atomics", "crc32", "asimddp" } },
    ["armv9-a"]   = { rank = 4, flags = { "asimd", "atomics", "crc32", "sve", "sve2" } },
}

function M.normalize_isa(isa, arch)
    arch = tostring(arch or "x86_64"):lower()
    if not isa or isa == "" or isa == "default" then
        return "baseline"
    end
    local low = tostring(isa):lower():gsub("_", "-")
    if low == "native" then return "native" end
    if arch == "x86_64" or arch == "amd64" then
        if low == "x86-64" or low == "x86-64-v1" or low == "v1" or low == "sse2" then return "x86-64-v1" end
        if low == "x86-64-v2" or low == "v2" or low == "sse4.2" or low == "sse4-2" then return "x86-64-v2" end
        if low == "x86-64-v3" or low == "v3" or low == "avx2" then return "x86-64-v3" end
        if low == "x86-64-v4" or low == "v4" or low == "avx512" or low == "avx-512" then return "x86-64-v4" end
    elseif arch == "aarch64" or arch == "arm64" then
        if low == "armv8" or low == "armv8-a" then return "armv8-a" end
        if low == "armv8.2" or low == "armv8.2-a" then return "armv8.2-a" end
        if low == "armv8.4" or low == "armv8.4-a" then return "armv8.4-a" end
        if low == "armv9" or low == "armv9-a" or low == "sve2" then return "armv9-a" end
    end
    return low
end

function M.isa_rank(isa, arch)
    arch = tostring(arch or "x86_64"):lower()
    local norm = M.normalize_isa(isa, arch)
    if norm == "baseline" then return 1 end
    if norm == "native" then return 99 end
    local tbl = (arch == "aarch64" or arch == "arm64") and M.AARCH64_LEVELS or M.X86_64_LEVELS
    local rec = tbl[norm]
    return rec and rec.rank or 1
end

function M.isa_required_flags(isa, arch)
    arch = tostring(arch or "x86_64"):lower()
    local norm = M.normalize_isa(isa, arch)
    local tbl = (arch == "aarch64" or arch == "arm64") and M.AARCH64_LEVELS or M.X86_64_LEVELS
    local rec = tbl[norm]
    return rec and util.deepcopy(rec.flags) or {}
end

function M.isa_compiler_flag(isa, arch)
    arch = tostring(arch or "x86_64"):lower()
    local norm = M.normalize_isa(isa, arch)
    if norm == "baseline" then return nil end
    if norm == "native" then return "-march=native" end
    if arch == "x86_64" or arch == "amd64" then
        if norm == "x86-64-v1" then return "-march=x86-64" end
        if norm == "x86-64-v2" or norm == "x86-64-v3" or norm == "x86-64-v4" then
            return "-march=" .. norm
        end
    elseif arch == "aarch64" or arch == "arm64" then
        if norm:match("^armv") then return "-march=" .. norm end
    end
    return "-march=" .. norm
end

--- Compute highest x86-64 or aarch64 microarchitecture level supported by a flag set.
function M.detect_cpu_level(flagSet, arch)
    arch = tostring(arch or "x86_64"):lower()
    flagSet = flagSet or {}
    local function hasAll(req)
        for _, f in ipairs(req) do
            if not flagSet[f] then
                -- Linux /proc/cpuinfo calls SSE4.1/4.2 `sse4_1`/`sse4_2`, ABM/LZCNT `abm` or `lzcnt`,
                -- and AVX2/FMA `avx2`/`fma`. Accept `lzcnt` as synonym for `abm`.
                if f == "abm" and flagSet["lzcnt"] then
                    -- ok
                elseif f == "sse3" and (flagSet["pni"] or flagSet["sse3"]) then
                    -- Linux x86 cpuinfo calls SSE3 "pni"
                else
                    return false
                end
            end
        end
        return true
    end
    if arch == "x86_64" or arch == "amd64" then
        for _, lvl in ipairs({ "x86-64-v4", "x86-64-v3", "x86-64-v2", "x86-64-v1" }) do
            if hasAll(M.X86_64_LEVELS[lvl].flags) then return lvl end
        end
        return "x86-64-v1"
    elseif arch == "aarch64" or arch == "arm64" then
        for _, lvl in ipairs({ "armv9-a", "armv8.4-a", "armv8.2-a", "armv8-a" }) do
            if hasAll(M.AARCH64_LEVELS[lvl].flags) then return lvl end
        end
        return "armv8-a"
    end
    return "baseline"
end

--- Check whether a host with `(hostLevel, hostFlagSet)` can execute an artifact
--- requiring `(reqLevel, reqFlags)`. Returns `ok, missingReason`.
function M.isa_compatible(reqLevel, reqFlags, hostLevel, hostFlagSet, arch)
    arch = tostring(arch or "x86_64"):lower()
    local normReq = M.normalize_isa(reqLevel, arch)
    local normHost = M.normalize_isa(hostLevel, arch)

    local needed = {}
    if type(reqFlags) == "table" and #reqFlags > 0 then
        for _, f in ipairs(reqFlags) do needed[#needed + 1] = f end
    elseif normReq ~= "baseline" and normReq ~= "native" then
        needed = M.isa_required_flags(normReq, arch)
    end

    if type(hostFlagSet) == "table" and next(hostFlagSet) ~= nil and #needed > 0 then
        local missing = {}
        for _, f in ipairs(needed) do
            local present = hostFlagSet[f]
            if not present and f == "abm" then present = hostFlagSet["lzcnt"] end
            if not present and f == "sse3" then present = hostFlagSet["pni"] end
            if not present then missing[#missing + 1] = f end
        end
        if #missing > 0 then
            table.sort(missing)
            return false, "missing CPU ISA flags: " .. table.concat(missing, ", ")
        end
        return true, nil
    end

    -- Fallback to level rank when full host flag set isn't populated.
    if normReq == "native" and normHost ~= "native" then
        return false, "artifact compiled with -march=native without recorded ISA flag set"
    end
    local rReq = M.isa_rank(normReq, arch)
    local rHost = M.isa_rank(normHost, arch)
    if rReq > rHost then
        return false, "requires ISA level " .. normReq .. " > target host " .. normHost
    end
    return true, nil
end

--------------------------------------------------------------------------------
-- 3. Four-Ring Dependency Coupling Taxonomy (extensible)

M.RING = {
    STORE = 0,
    LIBC = 1,
    SYSLIB = 2,
    KERNEL_DRIVER = 3,
}

M.RING_NAMES = {
    [0] = "store-hermetic",
    [1] = "base-libc",
    [2] = "system-hardware-lib",
    [3] = "kernel-driver-proprietary",
}

local SONAME_RULES = {
    -- Ring 3: kernel / GPU / proprietary driver runtimes
    { pattern = "^libcuda%.so",        ring = 3, tag = "cuda-driver" },
    { pattern = "^libcudart%.so",      ring = 3, tag = "cuda-runtime" },
    { pattern = "^libcublas",          ring = 3, tag = "cuda-toolkit" },
    { pattern = "^libcudnn",           ring = 3, tag = "cuda-cudnn" },
    { pattern = "^libnvinfer",         ring = 3, tag = "tensorrt" },
    { pattern = "^libnvidia%-ml%.so",  ring = 3, tag = "nvml-driver" },
    { pattern = "^libdcgm%.so",        ring = 3, tag = "dcgm-runtime" },
    { pattern = "^libamdhip64%.so",    ring = 3, tag = "rocm-hip" },
    { pattern = "^libhsa%-runtime",    ring = 3, tag = "rocm-hsa" },
    { pattern = "^libze_loader%.so",   ring = 3, tag = "intel-level-zero" },
    { pattern = "^libOpenCL%.so",      ring = 3, tag = "opencl-icd" },
    -- Ring 2: system / hardware runtime libraries
    { pattern = "^libnuma%.so",        ring = 2, tag = "numa" },
    { pattern = "^libibverbs%.so",     ring = 2, tag = "rdma-verbs" },
    { pattern = "^librdmacm%.so",      ring = 2, tag = "rdma-cm" },
    { pattern = "^libvulkan%.so",      ring = 2, tag = "vulkan-icd" },
    { pattern = "^libGL%.so",          ring = 2, tag = "opengl" },
    { pattern = "^libEGL%.so",         ring = 2, tag = "egl" },
    { pattern = "^libdrm%.so",         ring = 2, tag = "drm" },
    { pattern = "^libasound%.so",      ring = 2, tag = "alsa" },
    { pattern = "^libudev%.so",        ring = 2, tag = "udev" },
    { pattern = "^libsystemd%.so",     ring = 2, tag = "systemd" },
    -- Ring 1: base OS libc / loader / C++ runtime
    { pattern = "^libc%.so",           ring = 1, tag = "glibc" },
    { pattern = "^libm%.so",           ring = 1, tag = "glibc-math" },
    { pattern = "^libpthread%.so",     ring = 1, tag = "glibc-pthread" },
    { pattern = "^libdl%.so",          ring = 1, tag = "glibc-dl" },
    { pattern = "^librt%.so",          ring = 1, tag = "glibc-rt" },
    { pattern = "^libresolv%.so",      ring = 1, tag = "glibc-resolv" },
    { pattern = "^ld%-linux",          ring = 1, tag = "glibc-loader" },
    { pattern = "^ld%-musl",           ring = 1, tag = "musl-loader" },
    { pattern = "^libc%.musl",         ring = 1, tag = "musl" },
    { pattern = "^libgcc_s%.so",       ring = 1, tag = "libgcc" },
    { pattern = "^libstdc%+%+%.so",    ring = 1, tag = "libstdc++" },
    { pattern = "^libc%+%+%.so",       ring = 1, tag = "libc++" },
    { pattern = "^libc%+%+abi%.so",    ring = 1, tag = "libc++abi" },
    { pattern = "^libunwind%.so",      ring = 1, tag = "libunwind" },
}

--- Allow ports/plugins to register additional SONAME -> coupling ring rules
--- without editing the microkernel.
function M.register_soname_rule(pattern, ring, tag)
    table.insert(SONAME_RULES, 1, {
        pattern = tostring(pattern),
        ring = tonumber(ring) or 2,
        tag = tostring(tag or "custom"),
    })
end

function M.classify_soname(soname)
    local s = tostring(soname or "")
    for _, rule in ipairs(SONAME_RULES) do
        if s:match(rule.pattern) then
            return rule.ring, rule.tag
        end
    end
    return M.RING.STORE, "store-or-lib"
end

--------------------------------------------------------------------------------
-- 4. Canonical AbiProfile Normalization & Surface-Aware Slot Tagging

local function default_libc_for_os(osName)
    osName = tostring(osName or "linux"):lower()
    if osName == "darwin" then return "libsystem" end
    if osName == "windows" then return "ucrt" end
    return "glibc"
end

local function default_cxx_stdlib_for_os(osName)
    osName = tostring(osName or "linux"):lower()
    if osName == "darwin" then return "libc++" end
    return "libstdc++"
end

--- Parse `libc` shorthand such as `"glibc@2.28"` or `"musl"`.
function M.parse_libc(raw, fallbackVer)
    local s = tostring(raw or ""):lower()
    if s == "" then return nil, nil end
    local flavor, ver = s:match("^([%w_%-]+)@([%d%.]+)$")
    if flavor then
        if flavor == "gnu" then flavor = "glibc" end
        return flavor, ver
    end
    if s == "gnu" then s = "glibc" end
    return s, fallbackVer
end

function M.normalize_stdlib(raw, osName)
    local s = tostring(raw or ""):lower()
    if s == "" or s == "default" then
        return default_cxx_stdlib_for_os(osName)
    end
    if s == "libc++" or s == "libcxx" or s == "c++" or s == "llvm" then
        return "libc++"
    end
    if s == "libstdc++" or s == "libstdcxx" or s == "stdc++" or s == "gnu" then
        return "libstdc++"
    end
    return s
end

function M.normalize_surface(raw)
    local s = tostring(raw or ""):lower()
    if s == "c" or s == "c-abi" then return "c" end
    if s == "header" or s == "header-only" then return "header" end
    if s == "tool" or s == "cli" or s == "binary" then return "tool" end
    return "cxx"
end

--- Normalize a port's compiler compatibility policy:
---   * `"any"`        (default: built with Clang+lld as 1st-class citizen)
---   * `"gcc-only"`   (upstream strictly requires GCC; defaults to `.so` shared linkage)
---   * `"clang-only"` (upstream strictly requires Clang)
function M.normalize_compiler_policy(spec, fspec)
    spec = type(spec) == "table" and spec or {}
    fspec = type(fspec) == "table" and fspec or {}
    local raw = spec.compiler_policy or fspec.compiler_policy
    if raw and tostring(raw) ~= "" then
        local s = tostring(raw):lower():gsub("_", "-")
        if s == "gcc" or s == "gcc-only" or s == "gnu" then return "gcc-only" end
        if s == "clang" or s == "clang-only" or s == "llvm" then return "clang-only" end
        return "any"
    end
    if spec.requires_gcc == true or fspec.requires_gcc == true then
        return "gcc-only"
    end
    local supp = spec.supported_compilers or fspec.supported_compilers
    if type(supp) == "table" and #supp > 0 then
        local hasClang, hasGcc = false, false
        for _, c in ipairs(supp) do
            local cl = tostring(c):lower()
            if cl:find("clang", 1, true) or cl == "llvm" or cl == "zig" then hasClang = true end
            if cl:find("gcc", 1, true) or cl == "gnu" then hasGcc = true end
        end
        if hasGcc and not hasClang then return "gcc-only" end
        if hasClang and not hasGcc then return "clang-only" end
    end
    return "any"
end

--- Normalize compiler family to `"clang"` | `"gcc"` | `"zig"` | `nil`.
function M.normalize_compiler_family(raw)
    if not raw or tostring(raw) == "" then return nil end
    local s = tostring(raw):lower()
    if s == "zig" then return "zig" end
    if s:find("clang", 1, true) or s == "llvm" then return "clang" end
    if s:find("gcc", 1, true) or s:find("g++", 1, true) or s == "gnu" then return "gcc" end
    return nil
end

--- Map compiler family to its binary/static-archive ABI group (`"clang"` vs `"gcc"`).
--- `zig cc` uses the Clang/LLVM compiler frontend, so its static-archive ABI group is `"clang"`.
function M.compiler_abi_family(raw)
    local fam = M.normalize_compiler_family(raw)
    if fam == "zig" then return "clang" end
    return fam
end

function M.normalize_linkage(raw)
    if not raw or tostring(raw) == "" then return nil end
    local s = tostring(raw):lower()
    if s == "shared" or s == "dynamic" or s == "so" or s == "dylib" or s == "dll" then return "shared" end
    if s == "static" or s == "archive" or s == "a" then return "static" end
    if s == "mixed" or s == "both" then return "mixed" end
    if s == "header" or s == "header-only" then return "header" end
    if s == "tool" or s == "cli" or s == "binary" then return "tool" end
    return nil
end

--- Normalize an ABI profile table against optional `hostFacts`.
function M.normalize(raw, hostFacts)
    raw = type(raw) == "table" and raw or {}
    hostFacts = type(hostFacts) == "table" and hostFacts or {}
    local osName = tostring(raw.os or hostFacts.os or gcpkg.sys.os() or "linux"):lower()
    local arch = tostring(raw.arch or hostFacts.arch or gcpkg.sys.arch() or "x86_64"):lower()

    local libcFlavor, libcVer = M.parse_libc(raw.libc, raw.libc_version)
    if not libcFlavor then
        libcFlavor = hostFacts.libc or default_libc_for_os(osName)
    end
    if not libcVer and raw.libc_version and tostring(raw.libc_version) ~= "" then
        libcVer = tostring(raw.libc_version)
    end

    local cxxStdlib = M.normalize_stdlib(raw.cxx_stdlib or raw.stdlib, osName)
    local cxx11Abi = raw.cxx11_abi
    if cxx11Abi == nil then
        cxx11Abi = 1
    else
        cxx11Abi = (cxx11Abi == 0 or cxx11Abi == "0" or cxx11Abi == false) and 0 or 1
    end

    local isa = M.normalize_isa(raw.isa or raw.cpu_isa or raw.microarch, arch)
    local backend = tostring(raw.backend or "clang"):lower()
    if backend == "" then backend = "clang" end
    -- Explicit glibc floor version (e.g. `libc: glibc@2.28`) or musl with zig
    -- automatically selects the zig hermetic libc backend unless overridden.
    if not raw.backend and libcFlavor == "glibc" and libcVer and hostFacts.libc_version and
       M.cmp_version(libcVer, hostFacts.libc_version) < 0 then
        backend = "zig"
    end

    local gpuArch = raw.gpu_arch and tostring(raw.gpu_arch) ~= "" and tostring(raw.gpu_arch) or nil
    local numa = raw.numa
    if numa ~= nil then
        numa = (numa == true or tostring(numa) == "true" or tostring(numa) == "on")
    end

    return {
        os = osName,
        arch = arch,
        libc = libcFlavor,
        libc_version = libcVer, -- explicit target floor (nil => host default)
        cxx_stdlib = cxxStdlib,
        cxx11_abi = cxx11Abi,
        isa = isa,
        gpu_arch = gpuArch,
        numa = numa,
        backend = backend,
    }
end

--- True iff `profile` matches the default native host ABI (so existing store
--- keys `<name>-<version>` remain 100% cache-compatible).
function M.is_default(profile, hostFacts)
    hostFacts = hostFacts or {}
    local defOs = tostring(hostFacts.os or gcpkg.sys.os() or "linux"):lower()
    local defArch = tostring(hostFacts.arch or gcpkg.sys.arch() or "x86_64"):lower()
    local defLibc = hostFacts.libc or default_libc_for_os(defOs)
    local defStdlib = default_cxx_stdlib_for_os(defOs)

    if profile.os ~= defOs then return false end
    if profile.arch ~= defArch then return false end
    if profile.libc ~= defLibc then return false end
    if profile.libc_version and profile.libc_version ~= "" then return false end
    if profile.cxx_stdlib ~= defStdlib then return false end
    if (profile.cxx11_abi or 1) ~= 1 then return false end
    if profile.isa and profile.isa ~= "baseline" then return false end
    if profile.gpu_arch and profile.gpu_arch ~= "" then return false end
    if profile.numa ~= nil then return false end
    if profile.backend and profile.backend ~= "clang" then return false end
    return true
end

--- Project `profile` onto a port's `abi_surface`:
--- - `c`: strips `cxx_stdlib` & `cxx11_abi` so pure-C ports deduplicate across
---   `libc++` and `libstdc++` projects!
--- - `header`: binary-neutral (no binary ABI axes)
--- - `tool`: host-native (process boundary isolates build-time tools)
--- - `cxx`: full ABI tuple
function M.effective_for_surface(profile, surface, hostFacts)
    surface = M.normalize_surface(surface)
    local p = util.deepcopy(profile)
    if surface == "header" then
        return { surface = "header" }
    elseif surface == "tool" then
        return M.normalize({}, hostFacts)
    elseif surface == "c" then
        p.cxx_stdlib = "c"
        p.cxx11_abi = nil
        return p
    end
    return p
end

--- Short, deterministic, human-readable ABI tag for coexisting store slots.
--- Returns `nil` when effective ABI equals the default native host ABI.
function M.short_tag(profile, surface, hostFacts)
    surface = M.normalize_surface(surface)
    if surface == "header" or surface == "tool" then
        return nil
    end
    local eff = M.effective_for_surface(profile, surface, hostFacts)
    hostFacts = hostFacts or {}
    local defOs = tostring(hostFacts.os or gcpkg.sys.os() or "linux"):lower()
    local defArch = tostring(hostFacts.arch or gcpkg.sys.arch() or "x86_64"):lower()
    local defLibc = hostFacts.libc or default_libc_for_os(defOs)
    local defStdlib = default_cxx_stdlib_for_os(defOs)

    local isDef = (eff.os == defOs)
        and (eff.arch == defArch)
        and (eff.libc == defLibc)
        and (not eff.libc_version or eff.libc_version == "")
        and (surface == "c" or (eff.cxx_stdlib == defStdlib and (eff.cxx11_abi or 1) == 1))
        and (not eff.isa or eff.isa == "baseline")
        and (not eff.gpu_arch or eff.gpu_arch == "")
        and (eff.numa == nil)
        and (not eff.backend or eff.backend == "clang")
    if isDef then
        return nil
    end

    local parts = {}
    if eff.os ~= defOs or eff.arch ~= defArch then
        parts[#parts + 1] = eff.os .. "_" .. eff.arch
    end
    if eff.libc ~= defLibc or (eff.libc_version and eff.libc_version ~= "") then
        local lt = eff.libc
        if eff.libc_version and eff.libc_version ~= "" then
            lt = lt .. eff.libc_version:gsub("%.", "_")
        end
        parts[#parts + 1] = lt
    end
    if surface ~= "c" then
        if eff.cxx_stdlib ~= defStdlib then
            if eff.cxx_stdlib == "libc++" then
                parts[#parts + 1] = "libcxx"
            else
                parts[#parts + 1] = eff.cxx_stdlib:gsub("%+", "x")
            end
        end
        if eff.cxx11_abi == 0 then
            parts[#parts + 1] = "cxx03abi"
        end
    end
    if eff.isa and eff.isa ~= "baseline" then
        parts[#parts + 1] = eff.isa:gsub("[^%w]+", "")
    end
    if eff.gpu_arch and eff.gpu_arch ~= "" then
        parts[#parts + 1] = "gpu_" .. eff.gpu_arch:gsub("[^%w]+", "")
    end
    if eff.numa == true then
        parts[#parts + 1] = "numa"
    elseif eff.numa == false then
        parts[#parts + 1] = "nonuma"
    end
    if eff.backend and eff.backend ~= "clang" then
        parts[#parts + 1] = eff.backend
    end
    return #parts > 0 and table.concat(parts, "-") or nil
end

function M.fingerprint(profile, surface, hostFacts)
    local eff = M.effective_for_surface(profile, surface, hostFacts)
    if eff.surface == "header" then return "abi=header" end
    return table.concat({
        "os=" .. tostring(eff.os or ""),
        "arch=" .. tostring(eff.arch or ""),
        "libc=" .. tostring(eff.libc or "") .. (eff.libc_version and ("@" .. eff.libc_version) or ""),
        "stdlib=" .. tostring(eff.cxx_stdlib or "c"),
        "cxx11=" .. tostring(eff.cxx11_abi == nil and "na" or eff.cxx11_abi),
        "isa=" .. tostring(eff.isa or "baseline"),
        "gpu=" .. tostring(eff.gpu_arch or ""),
        "numa=" .. tostring(eff.numa == nil and "auto" or tostring(eff.numa)),
        "backend=" .. tostring(eff.backend or "clang"),
    }, "|")
end

--------------------------------------------------------------------------------
-- 5. Four-Tier Compatibility-Driven Migration Decision Engine
--
-- Given an installed artifact manifest (`m`) and a target machine's `HostProfile`
-- (`targetHost`), determine the MINIMAL safe migration action:
--   Level 0: "reuse-direct"    (binary & metadata already compatible; NO patchelf!)
--   Level 1: "rewrite-prefix"  (ELFs untouched; only text .pc/.cmake/.la/scripts rewritten)
--   Level 2: "patchelf"        (ABI proven compatible; surgical RPATH/INTERP update only)
--   Level 3: "rebuild"         (hard incompatibility; must recompile on/for target)

local function has_any_sm(artifactSms, targetSms)
    local tset = {}
    for _, sm in ipairs(targetSms or {}) do tset[tostring(sm)] = true end
    for _, sm in ipairs(artifactSms or {}) do
        if tset[tostring(sm)] then return true end
    end
    return false
end

local function min_sm(list)
    local best = nil
    for _, sm in ipairs(list or {}) do
        local n = tonumber(tostring(sm):match("(%d+)"))
        if n and (not best or n < best) then best = n end
    end
    return best
end

function M.compare(manifest, targetHost, opts)
    opts = opts or {}
    targetHost = targetHost or {}
    local reasons = {}
    local warnings = {}

    local scope = manifest.scope or "store"
    local oldRel = manifest.relocation or {}
    local audit = manifest.elf_audit or {}
    local artAbi = manifest.abi or {}
    local surface = M.normalize_surface(manifest.abi_surface)
    local ring = tonumber(manifest.compat_ring) or tonumber(audit.highest_ring) or 0
    local driverBinding = manifest.driver_binding or "hard" -- "hard" | "dlopen-stub"

    local function fail(code, detail)
        reasons[#reasons + 1] = { code = code, detail = detail }
    end
    local function warn(code, detail)
        warnings[#warnings + 1] = { code = code, detail = detail }
    end

    -- System-scoped ports (host SDK adapters, OS-level effects) always reinstall on target.
    if scope == "system" or oldRel.strategy == "reinstall" then
        fail("E_SYSTEM_SCOPE", "port has system scope / host-bound SDK effects")
    end

    -- Pure header-only or meta packages need only copy/prefix rewrite (never rebuild for ABI).
    local isBinary = (tonumber(audit.elf_count) or tonumber(oldRel.elf_count) or 0) > 0
        or (type(manifest.libs) == "table" and #manifest.libs > 0)
        or (type(manifest.binaries) == "table" and #manifest.binaries > 0)

    if surface ~= "header" and isBinary and next(targetHost) ~= nil then
        -- 1. OS & CPU architecture
        local artOs = tostring(artAbi.os or "linux"):lower()
        local artArch = tostring(artAbi.arch or "x86_64"):lower()
        local tgtOs = tostring(targetHost.os or artOs):lower()
        local tgtArch = tostring(targetHost.arch or artArch):lower()
        if artOs ~= tgtOs or artArch ~= tgtArch then
            fail("E_OS_ARCH_MISMATCH",
                 string.format("artifact %s/%s != target %s/%s", artOs, artArch, tgtOs, tgtArch))
        end

        -- 2. libc flavor & glibc version partial order
        local artLibc = artAbi.libc or (audit.libc_flavors and audit.libc_flavors[1])
        local tgtLibc = targetHost.libc
        local isStaticOnly = (audit.static_only == true) and (tonumber(audit.elf_count) or 0) > 0
            and (type(manifest.libs) ~= "table" or #manifest.libs == 0)

        -- Pure static executable (e.g. Go or static-musl binary) is libc-independent at runtime!
        if not isStaticOnly and artLibc and tgtLibc and artLibc ~= tgtLibc then
            fail("E_LIBC_MISMATCH",
                 string.format("artifact libc=%s is ABI-incompatible with target libc=%s", artLibc, tgtLibc))
        end
        if not isStaticOnly and artLibc == "glibc" and tgtLibc == "glibc" then
            local reqGlibc = audit.max_glibc or artAbi.libc_version
            local hostGlibc = targetHost.libc_version
            if reqGlibc and hostGlibc and M.cmp_version(reqGlibc, hostGlibc) > 0 then
                fail("E_GLIBC_VERSION_TOO_NEW",
                     string.format("artifact requires GLIBC_%s > target host glibc %s", reqGlibc, hostGlibc))
            end
        end

        -- 3. C++ stdlib ABI (for cxx libraries & dynamic libstdc++ symbol versions).
        --    If target host provides BOTH libstdc++ and libc++ (`has_libcxx == true`),
        --    a libc++ artifact is compatible with that host unless caller forces a
        --    specific target stdlib (`opts.require_cxx_stdlib`).
        if surface == "cxx" and artAbi.cxx_stdlib then
            if opts.require_cxx_stdlib and artAbi.cxx_stdlib ~= opts.require_cxx_stdlib then
                fail("E_CXX_STDLIB_MISMATCH",
                     string.format("artifact cxx_stdlib=%s != required %s", artAbi.cxx_stdlib, opts.require_cxx_stdlib))
            elseif artAbi.cxx_stdlib == "libc++" and targetHost.has_libcxx == false then
                fail("E_CXX_STDLIB_MISMATCH",
                     "artifact uses libc++ but target host has no libc++ runtime installed")
            elseif artAbi.cxx_stdlib ~= "libc++" and targetHost.cxx_stdlib and
                   artAbi.cxx_stdlib ~= targetHost.cxx_stdlib then
                fail("E_CXX_STDLIB_MISMATCH",
                     string.format("artifact cxx_stdlib=%s != target %s", artAbi.cxx_stdlib, targetHost.cxx_stdlib))
            end
        end
        if audit.max_glibcxx and targetHost.max_glibcxx and
           M.cmp_version(audit.max_glibcxx, targetHost.max_glibcxx) > 0 then
            fail("E_GLIBCXX_TOO_NEW",
                 string.format("artifact requires GLIBCXX_%s > target libstdc++ GLIBCXX_%s",
                               audit.max_glibcxx, targetHost.max_glibcxx))
        end

        -- 4. CPU ISA level & flags (prevents silent SIGILL on AVX/AVX2/AVX-512 mismatch)
        local reqIsa = artAbi.isa or "baseline"
        if audit.isa_levels and #audit.isa_levels > 0 then
            for _, lvl in ipairs(audit.isa_levels) do
                if M.isa_rank(lvl, artArch) > M.isa_rank(reqIsa, artArch) then
                    reqIsa = lvl
                end
            end
        end
        local defaultArchCap = (artArch == "aarch64" or artArch == "arm64") and "armv8-a" or "x86-64-v1"
        local isaOk, isaErr = M.isa_compatible(
            reqIsa,
            artAbi.cpu_flags,
            targetHost.cpu_level or defaultArchCap,
            targetHost.cpu_flags,
            artArch
        )
        if not isaOk then
            fail("E_ISA_INCOMPATIBLE", isaErr)
        end

        -- 5. Kernel page size (matters primarily on ARM64 4K vs 16K/64K allocators)
        local builtPageSize = manifest.host_page_size or (manifest.host_profile and manifest.host_profile.page_size)
        if manifest.page_size_sensitive and builtPageSize and targetHost.page_size and
           tonumber(builtPageSize) ~= tonumber(targetHost.page_size) then
            fail("E_PAGE_SIZE_MISMATCH",
                 string.format("artifact built for page_size=%s != target %s",
                               tostring(builtPageSize), tostring(targetHost.page_size)))
        end

        -- 6. Ring 2: NUMA & system hardware runtimes
        if ring >= M.RING.SYSLIB then
            local needed = audit.needed or {}
            for _, soname in ipairs(needed) do
                local sr, stag = M.classify_soname(soname)
                if sr == M.RING.SYSLIB and stag == "numa" then
                    if targetHost.has_libnuma == false then
                        fail("E_NUMA_INCOMPATIBLE",
                             "artifact links " .. soname .. " but target host has no libnuma")
                    elseif targetHost.libnuma_soname and targetHost.libnuma_soname ~= soname then
                        fail("E_NUMA_INCOMPATIBLE",
                             "artifact links " .. soname .. " != target " .. targetHost.libnuma_soname)
                    end
                end
            end
        end

        -- 7. Ring 3: Kernel / Driver / GPU (CUDA, ROCm, etc.)
        if ring >= M.RING.KERNEL_DRIVER and driverBinding ~= "dlopen-stub" then
            local tgtGpu = targetHost.gpu or {}
            local tgtNv = tgtGpu.nvidia
            local hasCuda = audit.has_nv_fatbin == true
            for _, soname in ipairs(audit.needed or {}) do
                local sr, stag = M.classify_soname(soname)
                if sr == M.RING.KERNEL_DRIVER and stag:match("^cuda") then
                    hasCuda = true
                end
            end
            if hasCuda then
                if not tgtNv or not tgtNv.driver_max_cuda then
                    fail("E_DRIVER_ABI_MISMATCH",
                         "artifact has Ring-3 CUDA/driver dependency but target host has no NVIDIA CUDA driver")
                else
                    local artCuda = artAbi.cuda_version or (manifest.host_profile and manifest.host_profile.cuda_version)
                    if artCuda and M.cmp_version(artCuda, tgtNv.driver_max_cuda) > 0 then
                        fail("E_DRIVER_ABI_MISMATCH",
                             string.format("artifact built for CUDA %s > target driver max CUDA %s",
                                           tostring(artCuda), tostring(tgtNv.driver_max_cuda)))
                    end
                    local artSms = (type(audit.cuda_sms) == "table" and #audit.cuda_sms > 0)
                        and audit.cuda_sms
                        or (artAbi.gpu_arch and { artAbi.gpu_arch } or {})
                    local tgtSms = tgtNv.gpu_sms or {}
                    if #artSms > 0 and #tgtSms > 0 and not has_any_sm(artSms, tgtSms) then
                        local ptxMin = min_sm(audit.cuda_ptx or {})
                        local tgtMin = min_sm(tgtSms)
                        if ptxMin and tgtMin and ptxMin <= tgtMin and not opts.strict_gpu_sass then
                            warn("W_CUDA_PTX_JIT",
                                 string.format("no exact SASS for target GPU sm_%d; relying on PTX compute_%d JIT",
                                               tgtMin, ptxMin))
                        else
                            fail("E_CUDA_SM_MISMATCH",
                                 string.format("artifact GPU SASS [%s] incompatible with target GPU [%s]",
                                               table.concat(artSms, ","), table.concat(tgtSms, ",")))
                        end
                    end
                end
            else
                -- Non-CUDA Ring-3 driver dependency (ROCm / Level-Zero / vendor driver)
                if not opts.allow_ring3_relocate then
                    fail("E_DRIVER_ABI_MISMATCH",
                         "Ring-3 kernel/driver-coupled binary requires target-side verification or rebuild")
                end
            end
        end
    end

    if #reasons > 0 then
        return {
            decision = "rebuild",
            compatible = false,
            ring = ring,
            reasons = reasons,
            warnings = warnings,
            needs_patchelf = false,
            needs_prefix_rewrite = false,
        }
    end

    -- All hard ABI / version / ISA / hardware checks PASSED!
    -- Decide minimal surgical intervention (NEVER run patchelf unnecessarily!).
    local oldStore = opts.old_store or ""
    local newStore = opts.new_store or oldStore
    local storeMoved = (oldStore ~= "" and newStore ~= "" and oldStore ~= newStore)

    local needsPatchelf = false
    if audit.has_old_store_rpath and storeMoved then
        needsPatchelf = true
    elseif storeMoved and type(audit.rpaths) == "table" then
        for _, rp in ipairs(audit.rpaths) do
            if tostring(rp):find(oldStore, 1, true) then
                needsPatchelf = true
                break
            end
        end
    end
    if not needsPatchelf and targetHost.interp and type(audit.interps) == "table" then
        for _, interp in ipairs(audit.interps) do
            if interp ~= "" and interp ~= targetHost.interp then
                needsPatchelf = true
                break
            end
        end
    end
    -- Fallback for legacy manifests written before elf_audit existed:
    if next(audit) == nil and oldRel.needs_patchelf and storeMoved then
        needsPatchelf = true
    end

    local needsPrefixRewrite = (oldRel.needs_prefix_rewrite == true) and storeMoved
    local decision = "reuse-direct"
    if needsPatchelf then
        decision = "patchelf"
    elseif needsPrefixRewrite then
        decision = "rewrite-prefix"
    end

    return {
        decision = decision,
        compatible = true,
        ring = ring,
        reasons = reasons,
        warnings = warnings,
        needs_patchelf = needsPatchelf,
        needs_prefix_rewrite = needsPrefixRewrite,
    }
end

return M
