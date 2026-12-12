-- Install channel plugin: conan
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

local M = { name = "conan", kind = "foreign" }

function M.probe()
    if gcpkg.have("conan") then
        local out, code = gcpkg.capture({ "conan", "--version" })
        if code == 0 then return true, (out or ""):gsub("%s+$", "") end
    end
    return false, "conan not found"
end

function M.resolve(ref, cfg)
    local ok, detail = M.probe()
    if not ok then error("conan channel unavailable: " .. tostring(detail)) end
    local out, code = gcpkg.capture({ "conan", "cache", "path", ref })
    if code ~= 0 or not out or util.trim(out) == "" then
        error("conan cannot locate cached package '" .. tostring(ref) .. "' (run `conan install --requires=" .. tostring(ref) .. "` first)")
    end
    local pfx = util.trim(out:match("[^\r\n]+") or "")
    local inc = util.join(pfx, "include")
    local lib = util.join(pfx, "lib")
    return {
        schema = 1,
        external = true,
        name = "conan:" .. ref,
        key = "conan-" .. tostring(ref):gsub("[^%w%._%-]", "_"),
        version = tostring(ref):match("/([^@]+)") or "conan",
        prefix = pfx,
        scope = "system",
        relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
        includes = fs.isdir(inc) and { inc } or {},
        libdirs = fs.isdir(lib) and { lib } or {},
        libs = {}, defines = {}, link_flags = {}, binaries = {},
        deps = {}, features = {}, provides = {},
    }
end

return M
