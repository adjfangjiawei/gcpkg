-- ports/channels/_common.lua -- Shared factory for versioned install-channel ports.
--
-- Each install channel (`apt`, `dnf`, `winget`, `brew`, `scoop`, `choco`,
-- `pacman`, `apk`, `zypper`, `nix`, `macports`, `pkg`, `flatpak`, `snap`,
-- `pkgconfig`, `vcpkg`, `conan`, `github`, `system`, ...) is a first-class
-- versioned port installing `<prefix>/share/gcpkg-channels/<name>.lua`.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local M = {}

function M.channel_port(opts)
    local name = assert(opts.name, "channel_port requires name")
    return recipe.define {
        name = "channels/" .. name,
        version = opts.version or "1.0.0",
        license = "0BSD",
        homepage = opts.homepage or "https://github.com/adjfangjiawei/gcpkg",
        description = opts.description or ("gcpkg install channel plugin: " .. name),
        abi_surface = "tool",
        scope = "store",
        dependencies = {},
        build = function(ctx)
            local srcFile = util.join(ctx.port_dir, "channel.lua")
            assert(fs.isfile(srcFile), "gcpkg: channels/" .. name .. ": missing channel.lua at " .. srcFile)
            local dstDir = util.join(ctx.prefix, "share", "gcpkg-channels")
            fs.mkdirs(dstDir)
            fs.write(util.join(dstDir, name .. ".lua"), fs.read(srcFile))
            return {
                includes = {},
                libdirs = {},
                libs = {},
                binaries = {},
            }
        end,
        exports = {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = {},
        },
    }
end

return M
