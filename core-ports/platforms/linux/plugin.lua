-- Linux platform plugin port activation (`core-ports/platforms/linux/plugin.lua`).
-- Actively registers Linux platform path/env service, ELF64 binary inspector,
-- and Linux host ABI axes (`os`, `arch`, `kernel`, `libc`, `isa`, `elf_binary`)
-- onto the microkernel bus & axis-driven ABI engine.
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
    return tostring(gcpkg and gcpkg.sys and gcpkg.sys.os and gcpkg.sys.os() or ""):lower() == "linux"
end

function M.activate(bus, dir, portId)
    local plat = load_local(dir, "platform.lua")
    plat._dir = dir
    plat.available = function() return is_current_host() end
    bus.register_service("platform", "linux", plat, { priority = is_current_host() and 100 or 10, port_id = portId, port_dir = dir })

    local bin = nil
    local function get_bin()
        if not bin then bin = load_local(dir, "binary.lua") end
        return bin
    end
    bus.register_service("binary_inspector", "linux", {
        format = "elf",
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
    local fs = require("gcpkg.fs")
    local util = require("gcpkg.util")

    -- Register Linux OS/arch/kernel/page_size/libc/ISA/ELF ABI axes dynamically!
    local probeMod = nil
    local function get_probe()
        if not probeMod then probeMod = load_local(dir, "probe.lua") end
        return probeMod
    end

    local function capture_quiet(argv, allowNonZero)
        local exec = require("gcpkg.exec")
        local ok, out, code = pcall(exec.capture, argv, { toolchain = false })
        if ok and type(out) == "string" and (allowNonZero or code == 0) then return out end
        return nil
    end

    abi.register_axis("os_arch_libc_isa", {
        priority = 10,
        probe = function(facts, opts)
            facts.os = tostring(gcpkg.sys.os() or "linux"):lower()
            facts.arch = tostring(gcpkg.sys.arch() or "x86_64"):lower()
            get_probe().probe(facts, { capture_quiet = capture_quiet, roots = opts and opts.roots })
        end,
        compact = function(facts, out)
            out.os = facts.os
            out.arch = facts.arch
            get_probe().compact(facts, out)
        end,
        format_host = function(facts)
            return get_probe().format_summary(facts)
        end,
        normalize = function(raw, hostFacts, profile)
            profile.os = tostring(raw.os or hostFacts.os or "linux"):lower()
            local a = tostring(raw.arch or hostFacts.arch or "x86_64"):lower()
            if a == "amd64" then a = "x86_64" elseif a == "arm64" then a = "aarch64" end
            profile.arch = a
            local libc = raw.libc or hostFacts.libc or "glibc"
            if tostring(libc):lower() == "gnu" then libc = "glibc" end
            profile.libc = tostring(libc):lower()
            profile.libc_version = raw.libc_version or (profile.libc == hostFacts.libc and hostFacts.libc_version or nil)
            profile.isa = tostring(raw.isa or "baseline"):lower()
        end,
        slot_tag = function(profile, surface)
            if surface == "header" or surface == "tool" then return nil end
            local parts = {}
            if profile.libc and profile.libc ~= "glibc" then parts[#parts + 1] = profile.libc end
            if profile.isa and profile.isa ~= "baseline" and profile.isa ~= "x86-64-v1" and profile.isa ~= "x86-64" then
                parts[#parts + 1] = profile.isa
            end
            return #parts > 0 and table.concat(parts, "-") or nil
        end,
        inspect_artifact = function(targetPath, audit, opts)
            local b = get_bin()
            if opts and opts.single_file then
                local info = b.inspect_file(targetPath)
                if info then
                    audit.binary_count = 1
                    audit.elf_count = 1
                    audit.static_only = info.is_static == true
                    audit.needed = info.needed or {}
                    audit.rpaths = info.rpaths or {}
                    audit.interps = info.interp and { info.interp } or {}
                    audit.isa_levels = info.isa_levels or {}
                    audit.libc_flavors = info.libc_flavors or {}
                    audit.cxx_runtimes = info.cxx_runtimes or {}
                    audit.max_libc_versions = info.max_libc_versions or {}
                    audit.max_stdlib_versions = info.max_stdlib_versions or {}
                    audit.max_glibc = info.max_glibc
                    audit.max_glibcxx = info.max_glibcxx
                    audit.highest_ring = math.max(audit.highest_ring or 0, info.highest_ring or 0)
                end
            elseif fs.isdir(targetPath) then
                local sum = b.inspect_prefix(targetPath, opts and opts.old_store, opts)
                if sum then
                    for k, v in pairs(sum) do audit[k] = v end
                end
            end
        end,
        compare_host = function(manifest, targetHost, opts, helpers)
            return get_probe().abi_compare(manifest, targetHost, opts, helpers)
        end,
    })
end

return M
