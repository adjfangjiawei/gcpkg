-- FreeBSD host probe plugin (`core-ports/platforms/freebsd/probe.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local M = { name = "platform-freebsd", priority = 10, is_core_probe = true }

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
    facts.kernel_version = util.trim(helpers.capture_quiet({ "uname", "-r" }) or "")
    facts.page_size = tonumber(util.trim(helpers.capture_quiet({ "getconf", "PAGESIZE" }) or "")) or tonumber(pd.page_size) or 4096
    facts.libc = pd.libc or "freebsd-libc"
    facts.libc_version = facts.kernel_version
    facts.interp = pd.interp or "/libexec/ld-elf.so.1"
    facts.cxx_stdlib = pd.cxx_stdlib or "libc++"
    facts.cpu_level = pd.cpu_level or "baseline"
    facts.cpu_flags = {}
end

function M.compact(facts, out)
    out.kernel_version = facts.kernel_version
    out.page_size = facts.page_size
    out.libc = facts.libc
    out.libc_version = facts.libc_version
    out.interp = facts.interp
    out.cxx_stdlib = facts.cxx_stdlib
    out.cpu_level = facts.cpu_level
end

function M.format_summary(facts)
    return table.concat({
        "os/arch      : " .. tostring(facts.os) .. "/" .. tostring(facts.arch) .. " (" .. tostring(facts.kernel_version or "?") .. ")",
        "libc         : " .. tostring(facts.libc) .. " (interp=" .. tostring(facts.interp or "none") .. ")",
        "c++ runtime  : " .. tostring(facts.cxx_stdlib or "libc++"),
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
