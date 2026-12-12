-- Vendor hardware/driver host probe plugin for `ports/nvidia/`.
-- Discovered dynamically by `lua/gcpkg/host_facts.lua` so the microkernel
-- contains ZERO NVIDIA/CUDA-specific probing logic.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local M = { name = "nvidia" }

function M.probe(facts, helpers)
    local driverVer = nil
    local procVer = fs.read("/proc/driver/nvidia/version")
    if procVer then
        driverVer = procVer:match("Module%s+([%d%.]+)")
    end

    local smi = helpers.capture_quiet({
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

    local driverMaxCuda = nil
    if smi and smi ~= "" then
        local hdr = helpers.capture_quiet({ "nvidia-smi" })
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

return M
