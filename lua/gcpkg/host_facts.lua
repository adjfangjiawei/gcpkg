-- gcpkg.host_facts -- Structured HostProfile collector for compatibility-driven
-- builds, conflict detection, and cross-machine store migration.
--
-- Collects OS/kernel, page size, libc flavor + version + dynamic linker,
-- CPU microarchitecture level + ISA flags, NUMA topology + libnuma, host C++
-- runtime versions, and extensible GPU/driver capabilities (via pluggable hooks).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local abi = require("gcpkg.abi")
local exec = require("gcpkg.exec")
local M = { _cached = nil, _gpu_probed = false, _probes = {}, _port_probes_cache = {} }

local function trim(s)
    return util.trim(tostring(s or ""))
end

local function capture_quiet(argv, allowNonZero)
    local ok, out, code = pcall(exec.capture, argv, { toolchain = false })
    if ok and type(out) == "string" and (allowNonZero or code == 0) then
        return out
    end
    return nil
end

--- Register an external host capability probe (e.g. ROCm, Vulkan, custom SDK).
--- `fn(facts)` may attach structured fields under `facts.extra[name]` or `facts.gpu[name]`.
function M.register_probe(name, fn)
    M._probes[tostring(name)] = fn
    M._cached = nil
    M._gpu_probed = false
end

local function detect_kernel_and_page(osName)
    if osName == "windows" then
        return "", 4096
    end
    local kernel = (osName == "linux") and trim(fs.read("/proc/sys/kernel/osrelease") or "") or ""
    if kernel == "" then
        kernel = trim(capture_quiet({ "uname", "-r" }) or "")
    end
    local pageSize = tonumber(trim(capture_quiet({ "getconf", "PAGESIZE" }) or "")) or 4096
    return kernel, pageSize
end

local function detect_cpu_flags(osName, arch)
    local flags = {}
    if osName == "linux" then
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
    end
    local level = abi.detect_cpu_level(flags, arch)
    return level, flags
end

local function default_glibc_interp(arch)
    if arch == "aarch64" or arch == "arm64" then
        return "/lib/ld-linux-aarch64.so.1"
    elseif arch == "riscv64" then
        return "/lib/ld-linux-riscv64-lp64d.so.1"
    end
    return "/lib64/ld-linux-x86-64.so.2"
end

local function detect_libc(osName, arch)
    if osName == "darwin" then
        return "libsystem", nil, "/usr/lib/dyld"
    elseif osName == "windows" then
        return "ucrt", nil, nil
    end

    -- Check dynamic loader paths matching host arch first.
    local muslInterp = nil
    local muslCands = { "/lib/ld-musl-" .. arch .. ".so.1" }
    if arch == "x86_64" or arch == "amd64" then
        muslCands[#muslCands + 1] = "/lib/ld-musl-x86_64.so.1"
    elseif arch == "aarch64" or arch == "arm64" then
        muslCands[#muslCands + 1] = "/lib/ld-musl-aarch64.so.1"
    end
    for _, cand in ipairs(muslCands) do
        if fs.isfile(cand) then muslInterp = cand; break end
    end

    local glibcInterp = nil
    local glibcCands = (arch == "aarch64" or arch == "arm64") and {
        "/lib/ld-linux-aarch64.so.1",
        "/lib/aarch64-linux-gnu/ld-linux-aarch64.so.1",
    } or {
        "/lib64/ld-linux-x86-64.so.2",
        "/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2",
    }
    for _, cand in ipairs(glibcCands) do
        if fs.isfile(cand) then glibcInterp = cand; break end
    end
    local fallbackGlibcInterp = glibcInterp or default_glibc_interp(arch)

    -- musl's ldd prints version and exits with status 1, so allowNonZero=true here.
    local out = capture_quiet({ "ldd", "--version" }, true)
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
            return "glibc", ver, fallbackGlibcInterp
        end
    end

    -- Fallback: `getconf GNU_LIBC_VERSION` -> "glibc 2.39"
    local gc = capture_quiet({ "getconf", "GNU_LIBC_VERSION" })
    if gc then
        local ver = gc:match("glibc%s+([%d%.]+)")
        if ver then
            return "glibc", ver, fallbackGlibcInterp
        end
    end

    if muslInterp and not glibcInterp then
        return "musl", nil, muslInterp
    end
    return "glibc", nil, fallbackGlibcInterp
end

local function detect_numa(osName, arch)
    if osName ~= "linux" then
        return 0, false, nil
    end
    local nodes = 0
    if fs.isdir("/sys/devices/system/node") then
        for _, name in ipairs(fs.listdir("/sys/devices/system/node") or {}) do
            if name:match("^node%d+$") then nodes = nodes + 1 end
        end
    end
    local hasLibnuma = false
    local soname = nil
    local multiarch = (arch == "aarch64" or arch == "arm64") and "aarch64-linux-gnu" or "x86_64-linux-gnu"
    for _, p in ipairs({
        "/usr/lib/" .. multiarch .. "/libnuma.so.1",
        "/lib/" .. multiarch .. "/libnuma.so.1",
        "/usr/lib64/libnuma.so.1",
        "/usr/lib/libnuma.so.1",
    }) do
        if fs.isfile(p) then
            hasLibnuma = true
            soname = "libnuma.so.1"
            break
        end
    end
    return nodes, hasLibnuma, soname
end

local function detect_cxx_runtimes(osName, arch)
    if osName == "darwin" then
        return nil, fs.isfile("/usr/lib/libc++.1.dylib") or true
    elseif osName == "windows" then
        return nil, false
    end
    local maxGlibcxx = nil
    local hasLibcxx = false
    local multiarch = (arch == "aarch64" or arch == "arm64") and "aarch64-linux-gnu" or "x86_64-linux-gnu"
    local libcxxCands = {
        "/usr/lib/" .. multiarch .. "/libc++.so.1",
        "/usr/lib64/libc++.so.1",
        "/usr/lib/libc++.so.1",
    }
    for _, v in ipairs({ "23", "22", "21", "20", "19", "18" }) do
        libcxxCands[#libcxxCands + 1] = "/usr/lib/llvm-" .. v .. "/lib/libc++.so.1"
    end
    for _, p in ipairs(libcxxCands) do
        if fs.isfile(p) then hasLibcxx = true; break end
    end

    -- Inspect host libstdc++.so.6 max GLIBCXX_3.4.xx version
    local stdcxxPath = nil
    for _, p in ipairs({
        "/usr/lib/" .. multiarch .. "/libstdc++.so.6",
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

-- Discover vendor hardware/SDK probe plugins (`<root>/<vendor>/probe.lua`)
-- dynamically so the microkernel contains ZERO vendor-specific GPU/driver logic.
local function discover_port_probes(roots)
    local okP, portMod = pcall(require, "gcpkg.port")
    local searchRoots = roots
    if not searchRoots and okP and portMod then
        searchRoots = (portMod.get_roots and portMod.get_roots()) or (portMod.default_roots and portMod.default_roots()) or {}
    end
    if okP and portMod and portMod.expand_roots then
        searchRoots = portMod.expand_roots(searchRoots or {})
    end
    local key = table.concat(searchRoots or {}, "\0")
    if M._port_probes_cache[key] then
        return M._port_probes_cache[key]
    end
    local out = {}
    local seen = {}
    for _, root in ipairs(searchRoots or {}) do
        if fs.isdir(root) then
            local entries = fs.listdir(root) or {}
            table.sort(entries)
            for _, entry in ipairs(entries) do
                if entry:sub(1, 1) ~= "." and entry:sub(1, 1) ~= "_" and not seen[entry] then
                    local probeFile = util.join(root, entry, "probe.lua")
                    if fs.isfile(probeFile) then
                        local ok, mod = pcall(gcpkg.sys.loadchunk, probeFile)
                        if ok and type(mod) == "table" and type(mod.probe) == "function" then
                            seen[entry] = true
                            out[#out + 1] = mod
                        end
                    end
                end
            end
        end
    end
    M._port_probes_cache[key] = out
    return out
end

--- Collect structured `HostProfile` for the current machine (cached per process).
function M.collect(opts)
    opts = opts or {}
    local helpers = { capture_quiet = capture_quiet }
    if M._cached and not opts.refresh then
        -- Upgrade cached facts if an earlier call used `skip_gpu = true`.
        if not opts.skip_gpu and not M._gpu_probed then
            M._port_probes = discover_port_probes(opts.roots)
            for _, plugin in ipairs(M._port_probes) do
                pcall(plugin.probe, M._cached, helpers)
            end
            M._gpu_probed = true
        end
        return M._cached
    end

    local osName = tostring(gcpkg.sys.os() or "linux"):lower()
    local arch = tostring(gcpkg.sys.arch() or "x86_64"):lower()
    local kernel, pageSize = detect_kernel_and_page(osName)
    local libc, libcVer, interp = detect_libc(osName, arch)
    local cpuLevel, cpuFlags = detect_cpu_flags(osName, arch)
    local numaNodes, hasLibnuma, libnumaSoname = detect_numa(osName, arch)
    local maxGlibcxx, hasLibcxx = detect_cxx_runtimes(osName, arch)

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
        gpu = {},
        extra = {},
    }

    M._gpu_probed = false
    if not opts.skip_gpu then
        M._port_probes = discover_port_probes(opts.roots)
        for _, plugin in ipairs(M._port_probes) do
            pcall(plugin.probe, facts, helpers)
        end
        M._gpu_probed = true
    end

    for _, name in ipairs(util.keys(M._probes)) do
        pcall(M._probes[name], facts, name)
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
        cxx_stdlib = facts.cxx_stdlib,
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
    local anyGpu = false
    for _, plugin in ipairs(M._port_probes or discover_port_probes()) do
        if type(plugin.format_summary) == "function" then
            local ok, s = pcall(plugin.format_summary, facts)
            if ok and type(s) == "string" and s ~= "" then
                lines[#lines + 1] = s
                anyGpu = true
            end
        end
    end
    if not anyGpu then
        lines[#lines + 1] = "gpu          : none detected"
    end
    return table.concat(lines, "\n")
end

return M
