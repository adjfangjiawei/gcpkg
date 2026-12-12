-- Install channel plugin: system
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

local M = { name = "system", kind = "foreign" }

function M.probe()
    return fs.isdir("/usr/include"), "/usr/include"
end

function M.resolve(name, cfg)
    local prefix = gcpkg.sys.getenv("GCPKG_SYSTEM_PREFIX") or "/usr"
    return {
        schema = 1,
        external = true,
        name = "system:" .. name,
        key = "system-" .. name,
        version = "system",
        prefix = prefix,
        scope = "system",
        system_effects = { "system:" .. name },
        relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
        includes = { util.join(prefix, "include") },
        libdirs = { util.join(prefix, "lib"), util.join(prefix, "lib64") },
        libs = {}, defines = {}, link_flags = {}, binaries = {},
        deps = {}, features = {}, provides = {},
    }
end

return M
