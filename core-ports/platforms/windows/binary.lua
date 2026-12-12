-- Windows PE/COFF binary inspector plugin (`core-ports/platforms/windows/binary.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local M = { format = "pe" }

local function read_head(path, n)
    if fs.read_head then return fs.read_head(path, n) end
    local d = fs.read(path)
    return d and d:sub(1, n) or nil
end

function M.is_binary(path)
    if not fs.isfile(path) then return false end
    local h = read_head(path, 2)
    return h ~= nil and h:sub(1, 2) == "MZ"
end
M.is_elf = M.is_binary

function M.detect_compilers() return {} end

function M.inspect_file(path)
    if not M.is_binary(path) then return nil end
    return {
        path = path, is_static = false, needed = {}, rpaths = {},
        isa_levels = {}, cxx_runtimes = {}, libc_flavors = { "ucrt" }, highest_ring = 1,
    }
end

function M.inspect_archive() return nil end

function M.inspect_prefix(prefix)
    local summary = {
        binary_count = 0, elf_count = 0, static_only = false, has_shared_libs = false,
        archive_count = 0, detected_linkage = "none",
        compilers = {}, archive_compilers = {}, interps = {}, needed = {}, rpaths = {},
        has_old_store_rpath = false, max_libc_versions = {}, max_stdlib_versions = {},
        isa_levels = {}, cxx_runtimes = {}, libc_flavors = {}, highest_ring = 0,
        archive_cxx_runtimes = {},
    }
    if not prefix or not fs.isdir(prefix) then return summary end
    for _, sub in ipairs({ "bin", "lib" }) do
        local d = util.join(prefix, sub)
        if fs.isdir(d) then
            for _, f in ipairs(fs.listdir(d) or {}) do
                local p = util.join(d, f)
                if M.is_binary(p) then
                    summary.binary_count = summary.binary_count + 1
                    summary.elf_count = summary.binary_count
                    if f:lower():match("%.dll$") then summary.has_shared_libs = true end
                elseif f:lower():match("%.lib$") or f:lower():match("%.a$") then
                    summary.archive_count = summary.archive_count + 1
                end
            end
        end
    end
    if summary.has_shared_libs and summary.archive_count > 0 then summary.detected_linkage = "mixed"
    elseif summary.has_shared_libs then summary.detected_linkage = "shared"
    elseif summary.archive_count > 0 then summary.detected_linkage = "static" end
    return summary
end

return M
