-- FreeBSD host probe plugin (`core-ports/platforms/freebsd/probe.lua`).
local util = require("gcpkg.util")
local M = { name = "platform-freebsd", priority = 10, is_core_probe = true }

function M.probe(facts, helpers)
    facts.kernel_version = util.trim(helpers.capture_quiet({ "uname", "-r" }) or "")
    facts.page_size = tonumber(util.trim(helpers.capture_quiet({ "getconf", "PAGESIZE" }) or "")) or 4096
    facts.libc = "freebsd-libc"
    facts.libc_version = facts.kernel_version
    facts.interp = "/libexec/ld-elf.so.1"
    facts.cxx_stdlib = "libc++"
    facts.cpu_level = "baseline"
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
