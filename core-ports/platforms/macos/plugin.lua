-- macOS platform plugin port activation (`core-ports/platforms/macos/plugin.lua`).
local M = {}

local function load_local(dir, name)
    local prev = _G.GCPKG_PORT_DIR
    _G.GCPKG_PORT_DIR = dir
    local ok, mod = pcall(gcpkg.sys.loadchunk, dir .. "/" .. name)
    _G.GCPKG_PORT_DIR = prev
    if not ok then error(mod) end
    return mod
end
local function is_current_host()
    local s = tostring(gcpkg and gcpkg.sys and gcpkg.sys.os and gcpkg.sys.os() or ""):lower()
    return s == "darwin" or s == "macos"
end

function M.activate(bus, dir, portId)
    local plat = load_local(dir, "platform.lua")
    plat._dir = dir
    plat.available = function() return is_current_host() end
    bus.register_service("platform", "macos", plat, { priority = is_current_host() and 100 or 10, port_id = portId, port_dir = dir })

    local bin = nil
    local function get_bin() if not bin then bin = load_local(dir, "binary.lua") end; return bin end
    bus.register_service("binary_inspector", "macos", {
        format = "macho",
        available = function() return is_current_host() end,
        is_binary = function(...) return get_bin().is_binary(...) end,
        is_elf = function(...) return get_bin().is_binary(...) end,
        detect_compilers = function(...) return get_bin().detect_compilers(...) end,
        inspect_file = function(...) return get_bin().inspect_file(...) end,
        inspect_archive = function(...) return get_bin().inspect_archive(...) end,
        inspect_prefix = function(...) return get_bin().inspect_prefix(...) end,
    }, { priority = is_current_host() and 100 or 10, port_id = portId, port_dir = dir })

    if not is_current_host() then return end
    local abi = require("gcpkg.abi")
    local probeMod = nil
    local function get_probe() if not probeMod then probeMod = load_local(dir, "probe.lua") end; return probeMod end
    local function capture_quiet(argv, allowNonZero)
        local exec = require("gcpkg.exec")
        local ok, out, code = pcall(exec.capture, argv, { toolchain = false })
        if ok and type(out) == "string" and (allowNonZero or code == 0) then return out end
        return nil
    end
    abi.register_axis("os_arch_libc_isa", {
        priority = 10,
        probe = function(facts, opts)
            facts.os = "darwin"
            facts.arch = tostring(gcpkg.sys.arch() or "arm64"):lower()
            get_probe().probe(facts, { capture_quiet = capture_quiet, roots = opts and opts.roots })
        end,
        compact = function(facts, out) out.os = facts.os; out.arch = facts.arch; get_probe().compact(facts, out) end,
        format_host = function(facts) return get_probe().format_summary(facts) end,
        compare_host = function(m, t, o, h) return get_probe().abi_compare(m, t, o, h) end,
    })
end

return M
