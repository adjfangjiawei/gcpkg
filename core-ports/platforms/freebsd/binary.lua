-- FreeBSD ELF binary inspector: reuses the ELF inspector from platforms/linux/binary.lua.
local dir = _G.GCPKG_PORT_DIR
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
if dir then
    local linuxDir = util.join(util.dirname(dir), "linux")
    local linuxBin = util.join(linuxDir, "binary.lua")
    if fs.isfile(linuxBin) then
        local prev = _G.GCPKG_PORT_DIR
        _G.GCPKG_PORT_DIR = linuxDir
        local ok, mod = pcall(gcpkg.sys.loadchunk, linuxBin)
        _G.GCPKG_PORT_DIR = prev
        if ok then return mod end
    end
end
return {
    format = "elf",
    is_binary = function() return false end,
    is_elf = function() return false end,
    detect_compilers = function() return {} end,
    inspect_file = function() return nil end,
    inspect_archive = function() return nil end,
    inspect_prefix = function() return { binary_count = 0, elf_count = 0, detected_linkage = "none", needed = {}, rpaths = {}, interps = {}, isa_levels = {}, cxx_runtimes = {}, libc_flavors = {}, compilers = {}, archive_compilers = {}, highest_ring = 0 } end,
}
