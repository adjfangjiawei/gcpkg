-- System hardware probe & Ring-2 ABI compatibility plugin for NUMA / libnuma
-- (`core-ports/system-lib/numactl--numactl/probe.lua`).
--
-- Discovered dynamically by `lua/gcpkg/host_facts.lua` and `lua/gcpkg/abi.lua`
-- so the microkernel contains ZERO NUMA/libnuma-specific probing or ABI logic.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local M = { name = "numa" }

function M.probe(facts)
    if facts.os ~= "linux" then
        facts.numa_nodes = 0
        facts.has_libnuma = false
        facts.libnuma_soname = nil
        return
    end
    local nodes = 0
    if fs.isdir("/sys/devices/system/node") then
        for _, name in ipairs(fs.listdir("/sys/devices/system/node") or {}) do
            if name:match("^node%d+$") then nodes = nodes + 1 end
        end
    end
    local hasLibnuma = false
    local soname = nil
    local arch = tostring(facts.arch or "x86_64"):lower()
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
    facts.numa_nodes = nodes
    facts.has_libnuma = hasLibnuma
    facts.libnuma_soname = soname
end

function M.compact(facts, out)
    out.numa_nodes = facts.numa_nodes
    out.has_libnuma = facts.has_libnuma
    out.libnuma_soname = facts.libnuma_soname
end

function M.format_summary(facts)
    return "numa         : nodes=" .. tostring(facts.numa_nodes or 0)
        .. ", libnuma=" .. tostring(facts.libnuma_soname or "absent")
end

function M.abi_compare(manifest, targetHost, opts, helpers)
    local ring = helpers.ring
    if ring < helpers.abi.RING.SYSLIB then return false end
    local audit = manifest.elf_audit or {}
    for _, soname in ipairs(audit.needed or {}) do
        local sr, stag = helpers.abi.classify_soname(soname)
        if sr == helpers.abi.RING.SYSLIB and stag == "numa" then
            if targetHost.has_libnuma == false then
                helpers.fail("E_NUMA_INCOMPATIBLE",
                    "artifact links " .. soname .. " but target host has no libnuma")
            elseif targetHost.libnuma_soname and targetHost.libnuma_soname ~= soname then
                helpers.fail("E_NUMA_INCOMPATIBLE",
                    "artifact links " .. soname .. " != target " .. targetHost.libnuma_soname)
            end
        end
    end
    return false
end

return M
