-- Windows host probe plugin (`core-ports/platforms/windows/probe.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cxxRules = require("gcpkg.cxx_abi_rules")
local yaml = require("gcpkg.yaml")
local M = { name = "platform-windows", priority = 10, is_core_probe = true }

local _portDir = _G.GCPKG_PORT_DIR
local _pdef = nil
local function pdef()
    if _pdef then return _pdef end
    if _portDir then
        local p = util.join(_portDir, "features.yaml")
        if fs.isfile(p) then
            local ok, parsed = pcall(yaml.parse, fs.read(p) or "")
            if ok and type(parsed) == "table" and type(parsed.probe_defaults) == "table" then
                _pdef = parsed.probe_defaults
                return _pdef
            end
        end
    end
    _pdef = {}
    return _pdef
end

function M.probe(facts, helpers)
    local pd = pdef()
    local rules = cxxRules.rules()
    local osDef = (rules.defaults_by_os or {}).windows or {}
    facts.kernel_version = ""
    facts.page_size = tonumber(pd.page_size) or 4096
    facts.libc = osDef.libc or pd.libc or "ucrt"
    facts.libc_version = nil
    facts.interp = nil
    facts.cxx_stdlib = osDef.cxx_stdlib or pd.cxx_stdlib or "msvc-stl"
    facts.cpu_level = pd.cpu_level or "baseline"
    facts.cpu_flags = {}
end

function M.compact(facts, out)
    out.page_size = facts.page_size
    out.libc = facts.libc
    out.cxx_stdlib = facts.cxx_stdlib
    out.cpu_level = facts.cpu_level
end

function M.format_summary(facts)
    return table.concat({
        "os/arch      : " .. tostring(facts.os) .. "/" .. tostring(facts.arch) .. " (page=4096B)",
        "libc         : " .. tostring(facts.libc or "ucrt"),
        "c++ runtime  : " .. tostring(facts.cxx_stdlib or "msvc-stl"),
    }, "\n")
end

function M.abi_compare(manifest, targetHost, opts, helpers)
    local artAbi = manifest.abi or {}
    if artAbi.os and targetHost.os and tostring(artAbi.os):lower() ~= tostring(targetHost.os):lower() then
        helpers.fail("E_OS_ARCH_MISMATCH", string.format("artifact os=%s != target %s", artAbi.os, targetHost.os))
    end
    if artAbi.arch and targetHost.arch and tostring(artAbi.arch):lower() ~= tostring(targetHost.arch):lower() then
        helpers.fail("E_OS_ARCH_MISMATCH", string.format("artifact arch=%s != target %s", artAbi.arch, targetHost.arch))
    end
    return false
end

return M
