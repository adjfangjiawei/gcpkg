-- gcpkg.host_facts -- Structured HostProfile collector for compatibility-driven
-- builds, conflict detection, and cross-machine store migration.
--
-- Collects OS/kernel, page size, libc flavor + version + dynamic linker,
-- CPU microarchitecture level + ISA flags, NUMA topology + libnuma, host C++
-- runtime versions, and extensible GPU/driver capabilities (via pluggable hooks).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local abi = require("gcpkg.abi")
local M = { _cached = nil, _probes = {} }

local function trim(s)
    return util.trim(tostring(s or ""))
end

local function capture_quiet(argv)
    local ok, out = pcall(gcpkg.capture, argv, {})
    if ok and type(out) == "string" then
        return out
    end
    return nil
end

--- Register an external host capability probe (e.g. ROCm, Vulkan, custom SDK).
--- `fn(facts)` may attach structured fields under `facts.extra[name]` or `facts.gpu[name]`.
function M.register_probe(name, fn)
    M._probes[tostring(name)] = fn
    M._cached = nil
end

local function detect_kernel_and_page()
    local kernel = trim(fs.read("/proc/sys/kernel/osrelease") or "")
    if kernel == "" then
        kernel = trim(capture_quiet({ "uname", "-r" }) or "")
    end
    local pageSize = tonumber(trim(capture_quiet({ "getconf", "PAGESIZE" }) or "")) or 4096
    return kernel, pageSize
end

local function detect_cpu_flags(arch)
    local flags = {}
    local txt = fs.read("/proc/cpuinfo")
    if txt then
        local line = txt:match("flags%s*:%s*([^\r\n]+)")
                  or txt:match("Features%s*:%s*([^\r\n]+)")
        if line then
            for tok in line:gmatch("%S+") do
                flags[tok:lower()] = true
            end
        end
    end
    local level = abi.detect_cpu_level(flags, arch)
    return level, flags
end

local function detect_libc(osName, arch)
    if osName == "darwin" then
        return "libsystem", nil, "/usr/lib/dyld"
    elseif osName == "windows" then
        return "ucrt", nil, nil
    end

    -- Check dynamic loader paths first (zero subprocesses if obvious).
    local muslInterp = nil
    for _, cand in ipairs({
        "/lib/ld-musl-" .. arch .. ".so.1",
        "/lib/ld-musl-x86_64.so.1",
        "/lib/ld-musl-aarch64.so.1",
    }) do
        if fs.isfile(cand) then muslInterp = cand; break end
    end

    local glibcInterp = nil
    for _, cand in ipairs({
        "/lib64/ld-linux-x86-64.so.2",
        "/lib/ld-linux-aarch64.so.1",
        "/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2",
        "/lib/aarch64-linux-gnu/ld-linux-aarch64.so.1",
    }) do
        if fs.isfile(cand) then glibcInterp = cand; break end
    end

    local out = capture_quiet({ "ldd", "--version" })
    if out then
        if out:lower():find("musl", 1, true) then
            local ver = out:match("Version%s+([%d%.]+)")
            return "musl", ver, muslInterp or "/lib/ld-musl-" .. arch .. ".so.1"
        end
        local firstLine = out:match("^([^\r\n]+)") or out
        local ver = firstLine:match("([23]%.%d+[%.%d]*)%s*$")
                 or firstLine:match("GLIBC[^%d]*([%d%.]+)")
                 or firstLine:match("%)%s+([%d%.]+)")
        if ver then
            return "glibc", ver, glibcInterp or "/lib64/ld-linux-x86-64.so.2"
        end
    end

    -- Fallback: `getconf GNU_LIBC_VERSION` -> "glibc 2.39"
    local gc = capture_quiet({ "getconf", "GNU_LIBC_VERSION" })
    if gc then
        local ver = gc:match("glibc%s+([%d%.]+)")
        if ver then
            return "glibc", ver, glibcInterp or "/lib64/ld-linux-x86-64.so.2"
        end
    end

    if muslInterp and not glibcInterp then
        return "musl", nil, muslInterp
    end
    return "glibc", nil, glibcInterp or "/lib64/ld-linux-x86-64.so.2"
end

local function detect_numa()
    local nodes = 0
    if fs.isdir("/sys/devices/system/node") then
        for _, name in ipairs(fs.listdir("/sys/devices/system/node") or {}) do
            if name:match("^node%d+$") then nodes = nodes + 1 end
        end
    end
    local hasLibnuma = false
    local soname = nil
    for _, p in ipairs({
        "/usr/lib/x86_64-linux-gnu/libnuma.so.1",
        "/usr/lib/aarch64-linux-gnu/libnuma.so.1",
        "/usr/lib64/libnuma.so.1",
        "/usr/lib/libnuma.so.1",
        "/lib/x86_64-linux-gnu/libnuma.so.1",
    }) do
        if fs.isfile(p) then
            hasLibnuma = true
            soname = "libnuma.so.1"
            break
        end
    end
    return nodes, hasLibnuma, soname
end

local function detect_cxx_runtimes()
    local maxGlibcxx = nil
    local hasLibcxx = false
    for _, p in ipairs({
        "/usr/lib/x86_64-linux-gnu/libc++.so.1",
        "/usr/lib/aarch64-linux-gnu/libc++.so.1",
        "/usr/lib/llvm-23/lib/libc++.so.1",
        "/usr/lib/llvm-22/lib/libc++.so.1",
        "/usr/lib/llvm-20/lib/libc++.so.1",
        "/usr/lib64/libc++.so.1",
    }) do
        if fs.isfile(p) then hasLibcxx = true; break end
    end

    -- Inspect host libstdc++.so.6 max GLIBCXX_3.4.xx version if readelf/strings is fast
    local stdcxxPath = nil
    for _, p in ipairs({
        "/usr/lib/x86_64-linux-gnu/libstdc++.so.6",
        "/usr/lib/aarch64-linux-gnu/libstdc++.so.6",
        "/usr/lib64/libstdc++.so.6",
        "/usr/lib/libstdc++.so.6",
    }) do
        if fs.isfile(p) then stdcxxPath = p; break end
    end
    if stdcxxPath then
        local out = capture_quiet({ "strings", stdcxxPath })
        if out then
            for ver in out:gmatch("GLIBCXX_(3%.4%.%d+)") do
                maxGlibcxx = abi.max_version(maxGlibcxx, ver)
            end
        end
    end
    return maxGlibcxx, hasLibcxx
end

local function detect_nvidia_gpu()
    local info = nil
    local driverVer = nil
    local procVer = fs.read("/proc/driver/nvidia/version")
    if procVer then
        driverVer = procVer:match("Module%s+([%d%.]+)")
    end

    local smi = capture_quiet({
        "nvidia-smi",
        "--query-gpu=driver_version,compute_cap",
        "--format=csv,noheader",
    })
    local sms, seenSm = {}, {}
    if smi and smi ~= "" then
        for line in smi:gmatch("[^\r\n]+") do
            local dv, cc = line:match("^%s*([%d%.]+)%s*,%s*([%d%.]+)")
            if dv and not driverVer then driverVer = dv end
            if cc then
                local maj, min = cc:match("^(%d+)%.(%d+)$")
                if maj and min then
                    local sm = "sm_" .. maj .. min
                    if not seenSm[sm] then
                        seenSm[sm] = true
                        sms[#sms + 1] = sm
                    end
                end
            end
        end
    end

    -- Also read CUDA version from `nvidia-smi` header or `/usr/local/cuda/version.json`
    local driverMaxCuda = nil
    if smi and smi ~= "" then
        local hdr = capture_quiet({ "nvidia-smi" })
        if hdr then
            driverMaxCuda = hdr:match("CUDA Version:%s*([%d%.]+)")
        end
    end
    local toolkitCuda = nil
    local cudaHome = gcpkg.sys.getenv("GCPKG_NVIDIA_HOME")
                  or gcpkg.sys.getenv("CUDA_HOME")
                  or "/usr/local/cuda"
    local vjson = fs.read(util.join(cudaHome, "version.json"))
    if vjson then
        toolkitCuda = vjson:match('"cuda"%s*:%s*{[^}]*"version"%s*:%s*"([%d%.]+)"')
    end

    local hasLibcuda = fs.isfile("/usr/lib/x86_64-linux-gnu/libcuda.so.1")
                    or fs.isfile("/usr/lib/wsl/lib/libcuda.so.1")
                    or fs.isfile("/usr/lib64/libcuda.so.1")
                    or fs.isfile(util.join(cudaHome, "lib64", "stubs", "libcuda.so"))

    if driverVer or driverMaxCuda or toolkitCuda or #sms > 0 or hasLibcuda then
        info = {
            driver_version = driverVer,
            driver_max_cuda = driverMaxCuda or toolkitCuda,
            toolkit_cuda = toolkitCuda,
            gpu_sms = sms,
            has_libcuda = hasLibcuda,
        }
    end
    return info
end

--- Collect structured `HostProfile` for the current machine (cached per process).
function M.collect(opts)
    opts = opts or {}
    if M._cached and not opts.refresh then
        return M._cached
    end

    local osName = tostring(gcpkg.sys.os() or "linux"):lower()
    local arch = tostring(gcpkg.sys.arch() or "x86_64"):lower()
    local kernel, pageSize = detect_kernel_and_page()
    local libc, libcVer, interp = detect_libc(osName, arch)
    local cpuLevel, cpuFlags = detect_cpu_flags(arch)
    local numaNodes, hasLibnuma, libnumaSoname = detect_numa()
    local maxGlibcxx, hasLibcxx = detect_cxx_runtimes()

    local gpu = {}
    if not opts.skip_gpu then
        local nv = detect_nvidia_gpu()
        if nv then gpu.nvidia = nv end
    end

    local facts = {
        schema = 1,
        os = osName,
        arch = arch,
        kernel_version = kernel,
        page_size = pageSize,
        libc = libc,
        libc_version = libcVer,
        interp = interp,
        cxx_stdlib = (osName == "darwin") and "libc++" or "libstdc++",
        max_glibcxx = maxGlibcxx,
        has_libcxx = hasLibcxx,
        cpu_level = cpuLevel,
        cpu_flags = cpuFlags,
        numa_nodes = numaNodes,
        has_libnuma = hasLibnuma,
        libnuma_soname = libnumaSoname,
        gpu = gpu,
        cuda_version = gpu.nvidia and (gpu.nvidia.toolkit_cuda or gpu.nvidia.driver_max_cuda) or nil,
        extra = {},
    }

    for name, fn in pairs(M._probes) do
        pcall(fn, facts, name)
    end

    M._cached = facts
    return facts
end

--- Compact serializable summary suitable for `manifest.json` and `gcpkg.lock`
--- (omits the verbose raw `/proc/cpuinfo` map of 100+ boolean flags, keeping
--- the canonical `cpu_level` and key ISA highlights).
function M.compact(facts)
    facts = facts or M.collect()
    local highlights = {}
    for _, f in ipairs({ "sse4_2", "avx", "avx2", "fma", "avx512f", "avx512bw", "avx512vl", "sve", "sve2" }) do
        if facts.cpu_flags and facts.cpu_flags[f] then
            highlights[#highlights + 1] = f
        end
    end
    return {
        os = facts.os,
        arch = facts.arch,
        kernel_version = facts.kernel_version,
        page_size = facts.page_size,
        libc = facts.libc,
        libc_version = facts.libc_version,
        interp = facts.interp,
        max_glibcxx = facts.max_glibcxx,
        has_libcxx = facts.has_libcxx,
        cpu_level = facts.cpu_level,
        cpu_highlights = highlights,
        numa_nodes = facts.numa_nodes,
        has_libnuma = facts.has_libnuma,
        libnuma_soname = facts.libnuma_soname,
        gpu = facts.gpu,
        cuda_version = facts.cuda_version,
    }
end

function M.format_summary(facts)
    facts = facts or M.collect()
    local lines = {
        "os/arch      : " .. tostring(facts.os) .. "/" .. tostring(facts.arch)
            .. " (kernel " .. tostring(facts.kernel_version or "?")
            .. ", page=" .. tostring(facts.page_size or 4096) .. "B)",
        "libc         : " .. tostring(facts.libc) .. " " .. tostring(facts.libc_version or "?")
            .. " (interp=" .. tostring(facts.interp or "none") .. ")",
        "c++ runtimes : libstdc++(max GLIBCXX_" .. tostring(facts.max_glibcxx or "?")
            .. "), libc++=" .. (facts.has_libcxx and "available" or "not-found-on-host"),
        "cpu isa      : " .. tostring(facts.cpu_level or "baseline"),
        "numa         : nodes=" .. tostring(facts.numa_nodes or 0)
            .. ", libnuma=" .. tostring(facts.libnuma_soname or "absent"),
    }
    if facts.gpu and facts.gpu.nvidia then
        local nv = facts.gpu.nvidia
        lines[#lines + 1] = "gpu (nvidia) : driver=" .. tostring(nv.driver_version or "?")
            .. ", max_cuda=" .. tostring(nv.driver_max_cuda or "?")
            .. ", toolkit=" .. tostring(nv.toolkit_cuda or "?")
            .. ", sms=[" .. table.concat(nv.gpu_sms or {}, ",") .. "]"
    else
        lines[#lines + 1] = "gpu          : none detected"
    end
    return table.concat(lines, "\n")
end

return M
