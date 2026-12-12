-- Install channel plugin: system
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

local M = { name = "system", kind = "foreign" }

local function system_prefix()
    local envPfx = gcpkg.sys.getenv("GCPKG_SYSTEM_PREFIX")
    if type(envPfx) == "string" and envPfx ~= "" then
        return envPfx:gsub("\\", "/")
    end
    return "/usr"
end

function M.probe()
    local pfx = system_prefix()
    local inc = util.join(pfx, "include")
    if fs.isdir(inc) then return true, inc end
    if fs.isdir(pfx) then return true, pfx end
    return false, inc .. " not found"
end

function M.resolve(name, cfg)
    if type(name) ~= "string" or util.trim(name) == "" then
        error("system channel: invalid package name: " .. tostring(name))
    end
    local prefix = system_prefix()
    local includes = fs.isdir(util.join(prefix, "include")) and { util.join(prefix, "include") } or {}
    local libdirs = {}
    for _, sub in ipairs({ "lib", "lib64" }) do
        local d = util.join(prefix, sub)
        if fs.isdir(d) then libdirs[#libdirs + 1] = d end
    end
    local binaries = fs.isdir(util.join(prefix, "bin")) and { util.join(prefix, "bin") } or {}
    return {
        schema = 1,
        external = true,
        name = "system:" .. name,
        key = "system-" .. name:gsub("[^%w%._%-]", "_"),
        version = "system",
        prefix = prefix,
        scope = "system",
        system_effects = { "system:" .. name },
        relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
        includes = includes,
        libdirs = libdirs,
        binaries = binaries,
        libs = {}, defines = {}, link_flags = {},
        deps = {}, features = {}, provides = {},
    }
end

return M
