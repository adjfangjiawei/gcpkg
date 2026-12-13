-- Vendor hardware/driver host probe, ELF `.nv_fatbin` inspector, and Ring-3
-- ABI compatibility plugin for `ports/nvidia/`.
--
-- Discovered dynamically by `host_facts.lua`, `elf.lua`, and `abi.lua` so the
-- microkernel contains ZERO NVIDIA/CUDA-specific probing, ELF, or ABI logic.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local exec = require("gcpkg.exec")

local M = { name = "nvidia" }

local function nonempty_env(k)
    local v = gcpkg.sys.getenv(k)
    if type(v) == "string" and v ~= "" then return v:gsub("\\", "/") end
    return nil
end

local function cuda_home()
    return nonempty_env("GCPKG_NVIDIA_HOME")
        or nonempty_env("CUDA_HOME")
        or nonempty_env("CUDA_PATH")
        or "/usr/local/cuda"
end

local function find_cuobjdump()
    local home = cuda_home()
    local ext = (gcpkg.sys.os() == "windows") and ".exe" or ""
    local cand = util.join(home, "bin", "cuobjdump" .. ext)
    if fs.isfile(cand) then return cand end
    local pathEnv = gcpkg.sys.getenv("PATH") or ""
    local sepPat = (gcpkg.sys.os() == "windows") and "[^;]+" or "[^:]+"
    for d in pathEnv:gmatch(sepPat) do
        local p = util.join(d, "cuobjdump" .. ext)
        if fs.isfile(p) then return p end
    end
    return nil
end

function M.probe(facts, helpers)
    local driverVer = nil
    local procVer = fs.read("/proc/driver/nvidia/version")
    if procVer then
        driverVer = procVer:match("Module[^%d\r\n]+([%d]+%.[%d%.]+)")
    end

    local smi = helpers.capture_quiet({
        "nvidia-smi",
        "--query-gpu=driver_version,compute_cap",
        "--format=csv,noheader",
    })
    local sms, seenSm = {}, {}
    if smi and smi ~= "" then
        for line in smi:gmatch("[^\r\n]+") do
            local c1, c2 = line:match("^([^,]+),?(.*)$")
            local dv = c1 and c1:match("([%d]+%.[%d%.]+)") or nil
            local cc = c2 and c2:match("(%d+%.%d+)") or nil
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

    local driverMaxCuda = nil
    if smi and smi ~= "" then
        local hdr = helpers.capture_quiet({ "nvidia-smi" })
        if hdr then
            driverMaxCuda = hdr:match("CUDA Version:%s*([%d%.]+)")
        end
    end

    local toolkitCuda = nil
    local home = cuda_home()
    local vjson = fs.read(util.join(home, "version.json"))
    if vjson then
        toolkitCuda = vjson:match('"cuda"%s*:%s*{[^}]*"version"%s*:%s*"([%d%.]+)"')
    end

    local winDir = nonempty_env("SystemRoot") or "C:/Windows"
    local hasLibcuda = fs.isfile("/usr/lib/x86_64-linux-gnu/libcuda.so.1")
                    or fs.isfile("/usr/lib/aarch64-linux-gnu/libcuda.so.1")
                    or fs.isfile("/usr/lib/wsl/lib/libcuda.so.1")
                    or fs.isfile("/usr/lib64/libcuda.so.1")
                    or fs.isfile(util.join(home, "lib64", "stubs", "libcuda.so"))
                    or fs.isfile(util.join(home, "lib", "x64", "cuda.lib"))
                    or fs.isfile(util.join(winDir, "System32", "nvcuda.dll"))

    if driverVer or driverMaxCuda or toolkitCuda or #sms > 0 or hasLibcuda then
        facts.gpu = facts.gpu or {}
        facts.gpu.nvidia = {
            driver_version = driverVer,
            driver_max_cuda = driverMaxCuda or toolkitCuda,
            toolkit_cuda = toolkitCuda,
            gpu_sms = sms,
            has_libcuda = hasLibcuda,
        }
        facts.cuda_version = toolkitCuda or driverMaxCuda
    end
end

function M.compact(facts, out)
    if facts.cuda_version ~= nil then
        out.cuda_version = facts.cuda_version
    end
end

function M.format_summary(facts)
    if facts.gpu and facts.gpu.nvidia then
        local nv = facts.gpu.nvidia
        return "gpu (nvidia) : driver=" .. tostring(nv.driver_version or "?")
            .. ", max_cuda=" .. tostring(nv.driver_max_cuda or "?")
            .. ", toolkit=" .. tostring(nv.toolkit_cuda or "?")
            .. ", sms=[" .. table.concat(nv.gpu_sms or {}, ",") .. "]"
    end
    return nil
end

local function add_unique(list, seen, val)
    if val and val ~= "" and not seen[val] then
        seen[val] = true
        list[#list + 1] = val
    end
end

function M.elf_inspect(path, readelfOut, res, helpers)
    if type(readelfOut) ~= "string" or not readelfOut:find("nv_fatbin", 1, true) then
        return
    end
    res.has_nv_fatbin = true
    res.cuda_sms = res.cuda_sms or {}
    res.cuda_ptx = res.cuda_ptx or {}
    res.highest_ring = math.max(res.highest_ring or 0, helpers.abi.RING.KERNEL_DRIVER)
    local cuobjdump = find_cuobjdump()
    if cuobjdump then
        local ok, out, code = pcall(exec.capture, { cuobjdump, "--list-elf", path }, { toolchain = false })
        local seenSm = {}
        if ok and code == 0 and out then
            for sm in out:gmatch("sm_(%d+)") do
                add_unique(res.cuda_sms, seenSm, "sm_" .. sm)
            end
        end
        local ok2, out2, code2 = pcall(exec.capture, { cuobjdump, "--list-ptx", path }, { toolchain = false })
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

function M.elf_merge(summary, info)
    if info.has_nv_fatbin then summary.has_nv_fatbin = true end
    if type(info.cuda_sms) == "table" and #info.cuda_sms > 0 then
        summary.cuda_sms = summary.cuda_sms or {}
        local seen = {}
        for _, v in ipairs(summary.cuda_sms) do seen[v] = true end
        for _, sm in ipairs(info.cuda_sms) do add_unique(summary.cuda_sms, seen, sm) end
    end
    if type(info.cuda_ptx) == "table" and #info.cuda_ptx > 0 then
        summary.cuda_ptx = summary.cuda_ptx or {}
        local seen = {}
        for _, v in ipairs(summary.cuda_ptx) do seen[v] = true end
        for _, ptx in ipairs(info.cuda_ptx) do add_unique(summary.cuda_ptx, seen, ptx) end
    end
end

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

-- Ring-3 NVIDIA/CUDA compatibility verification. Returns true if handled.
function M.abi_compare(manifest, targetHost, opts, helpers)
    if helpers.ring < helpers.abi.RING.KERNEL_DRIVER or helpers.driver_binding == "dlopen-stub" then
        return false
    end
    local cxxRules = require("gcpkg.cxx_abi_rules")
    local audit = manifest.binary_audit or manifest.elf_audit or {}
    local artAbi = manifest.abi or {}
    local hasCuda = audit.has_nv_fatbin == true
    for _, soname in ipairs(audit.needed or {}) do
        local sr, stag = cxxRules.classify_soname(soname)
        if sr == helpers.abi.RING.KERNEL_DRIVER and tostring(stag):match("^cuda") then
            hasCuda = true
        end
    end
    if not hasCuda then return false end

    local tgtGpu = targetHost.gpu or {}
    local tgtNv = tgtGpu.nvidia
    if not tgtNv or not tgtNv.driver_max_cuda then
        helpers.fail("E_DRIVER_ABI_MISMATCH",
            "artifact has Ring-3 CUDA/driver dependency but target host has no NVIDIA CUDA driver")
        return true
    end
    local artCuda = artAbi.cuda_version or (manifest.host_profile and manifest.host_profile.cuda_version)
    if artCuda and helpers.abi.cmp_version(artCuda, tgtNv.driver_max_cuda) > 0 then
        helpers.fail("E_DRIVER_ABI_MISMATCH",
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
            helpers.warn("W_CUDA_PTX_JIT",
                string.format("no exact SASS for target GPU sm_%d; relying on PTX compute_%d JIT",
                    tgtMin, ptxMin))
        else
            helpers.fail("E_CUDA_SM_MISMATCH",
                string.format("artifact GPU SASS [%s] incompatible with target GPU [%s]",
                    table.concat(artSms, ","), table.concat(tgtSms, ",")))
        end
    end
    return true
end

return M
