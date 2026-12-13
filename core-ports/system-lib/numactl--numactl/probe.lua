-- System hardware probe & Ring-2 ABI compatibility plugin for NUMA / libnuma
-- (`core-ports/system-lib/numactl--numactl/probe.lua`).
-- Pure behavior over sibling `probe.yaml`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local CFG = (PORT_DIR ~= "" and yaml.parse_file(util.join(PORT_DIR, "probe.yaml"))) or {}
local PCFG = type(CFG.probe) == "table" and CFG.probe or {}

local M = { name = "numa" }

function M.probe(facts)
    if facts.os ~= "linux" then
        facts.numa_nodes = 0
        facts.has_libnuma = false
        facts.libnuma_soname = nil
        return
    end
    local nodes = 0
    local nodeDir = PCFG.sysfs_node_dir or "/sys/devices/system/node"
    local nodePat = PCFG.node_pattern or "^node%d+$"
    if fs.isdir(nodeDir) then
        for _, name in ipairs(fs.listdir(nodeDir) or {}) do
            if name:match(nodePat) then nodes = nodes + 1 end
        end
    end
    local hasLibnuma = false
    local foundSoname = nil
    local arch = tostring(facts.arch or "x86_64"):lower()
    local mmap = PCFG.multiarch_map or {}
    local multiarch = mmap[arch] or mmap.default or "x86_64-linux-gnu"
    local soname = PCFG.soname or "libnuma.so.1"
    for _, tmpl in ipairs(PCFG.search_paths or {}) do
        local p = tostring(tmpl):gsub("{multiarch}", multiarch):gsub("{soname}", soname)
        if fs.isfile(p) then
            hasLibnuma = true
            foundSoname = soname
            break
        end
    end
    facts.numa_nodes = nodes
    facts.has_libnuma = hasLibnuma
    facts.libnuma_soname = foundSoname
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
    local sysExtRing = helpers.abi.RING.SYSTEM_EXT or 2
    if ring < sysExtRing then return false end
    local cxxRules = require("gcpkg.cxx_abi_rules")
    local audit = manifest.binary_audit or manifest.elf_audit or {}
    for _, soname in ipairs(audit.needed or {}) do
        local sr, stag = cxxRules.classify_soname(soname)
        if sr == sysExtRing and stag == "numa" then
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
