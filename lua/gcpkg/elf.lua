-- gcpkg.elf -- Pure microkernel binary & static-archive inspector dispatcher.
--
-- Microkernel contract:
--   Contains ZERO binary format magic bytes, binary header parsers, `readelf`/
--   `nm`/`otool`/`dumpbin` invocations, or concrete OS/libc/stdlib rules.
--   All concrete binary inspection delegates dynamically to the active OS
--   platform plugin's `binary.lua` (`core-ports/platforms/<os>/binary.lua`)
--   plus registered section-inspector hooks from port `probe.lua` plugins.
local platform = require("gcpkg.platform")

local M = {
    _section_inspectors = {},
    _compiler_sigs = {},
}

function M.register_section_inspector(name, fn)
    M._section_inspectors[tostring(name)] = fn
end

function M.register_compiler_signature(pattern, family, lower)
    M._compiler_sigs[#M._compiler_sigs + 1] = {
        pattern = tostring(pattern),
        family = tostring(family),
        lower = lower == true,
    }
end

local function empty_summary()
    return {
        binary_count = 0, elf_count = 0, static_only = false, has_shared_libs = false,
        archive_count = 0, detected_linkage = "none",
        compilers = {}, archive_compilers = {}, interps = {}, needed = {}, rpaths = {},
        has_old_store_rpath = false,
        max_libc_versions = {}, max_stdlib_versions = {},
        isa_levels = {}, cxx_runtimes = {}, libc_flavors = {},
        highest_ring = 0, archive_cxx_runtimes = {},
    }
end

function M.is_binary(path)
    local b = platform.binary()
    if b and type(b.is_binary) == "function" then
        return b.is_binary(path)
    end
    return false
end
M.is_elf = M.is_binary

function M.detect_compilers(path)
    local b = platform.binary()
    if b and type(b.detect_compilers) == "function" then
        return b.detect_compilers(path, M._compiler_sigs)
    end
    return {}
end

function M.inspect_file(path)
    local b = platform.binary()
    if b and type(b.inspect_file) == "function" then
        return b.inspect_file(path, M._section_inspectors)
    end
    return nil
end

function M.inspect_archive(path)
    local b = platform.binary()
    if b and type(b.inspect_archive) == "function" then
        return b.inspect_archive(path, M._compiler_sigs)
    end
    return nil
end

function M.inspect_prefix(prefix, oldStore, opts)
    local b = platform.binary()
    if b and type(b.inspect_prefix) == "function" then
        return b.inspect_prefix(prefix, oldStore, opts, M._section_inspectors, M._compiler_sigs)
    end
    return empty_summary()
end

return M
