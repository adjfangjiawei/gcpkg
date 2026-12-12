-- macOS Mach-O binary inspector plugin (`core-ports/platforms/macos/binary.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local exec = require("gcpkg.exec")

local M = { format = "macho" }

local function read_head(path, n)
    if fs.read_head then return fs.read_head(path, n) end
    local d = fs.read(path)
    return d and d:sub(1, n) or nil
end

function M.is_binary(path)
    if not fs.isfile(path) then return false end
    local h = read_head(path, 4)
    if not h or #h < 4 then return false end
    local b1, b2, b3, b4 = h:byte(1, 4)
    return (b1 == 0xcf and b2 == 0xfa and b3 == 0xed and b4 == 0xfe)
        or (b1 == 0xfe and b2 == 0xed and b3 == 0xfa and b4 == 0xcf)
        or (b1 == 0xca and b2 == 0xfe and b3 == 0xba and b4 == 0xbe)
end
M.is_elf = M.is_binary

function M.detect_compilers() return {} end

function M.inspect_file(path)
    if not M.is_binary(path) then return nil end
    local needed = {}
    if exec.have("otool") then
        local ok, out, code = pcall(exec.capture, { "otool", "-L", path }, { toolchain = false })
        if ok and code == 0 and type(out) == "string" then
            for line in out:gmatch("[^\r\n]+") do
                local lib = line:match("^%s+([^%s]+)%s+%(")
                if lib then needed[#needed + 1] = lib end
            end
        end
    end
    return {
        path = path, is_static = (#needed == 0), needed = needed, rpaths = {},
        isa_levels = {}, cxx_runtimes = {}, libc_flavors = { "libsystem" }, highest_ring = 1,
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
                    if f:match("%.dylib$") then summary.has_shared_libs = true end
                elseif f:match("%.a$") then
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
