-- core-ports/channels/_common.lua -- Shared factory for versioned install-channel ports.
--
-- Each install channel (`apt`, `dnf`, `winget`, `brew`, `scoop`, `choco`,
-- `pacman`, `apk`, `zypper`, `nix`, `macports`, `pkg`, `flatpak`, `snap`,
-- `pkgconfig`, `vcpkg`, `conan`, `github`, `system`, ...) is a first-class
-- versioned port installing `<prefix>/share/gcpkg-channels/<name>.lua`.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local M = {}

-- Pure-process factory for versioned install-channel ports.
-- All static metadata (port, version, license, homepage, description,
-- abi_surface, dependencies) lives exclusively in sibling `features.yaml`.
function M.channel_port()
    return recipe.define {
        build = function(ctx)
            local chName = util.basename(ctx.port_dir)
            local srcFile = util.join(ctx.port_dir, "channel.lua")
            assert(fs.isfile(srcFile), "gcpkg: channels/" .. chName .. ": missing channel.lua at " .. srcFile)
            local body = assert(fs.read(srcFile), "gcpkg: channels/" .. chName .. ": failed to read " .. srcFile)
            local dstDir = util.join(ctx.prefix, "share", "gcpkg-channels")
            fs.mkdirs(dstDir)
            fs.write(util.join(dstDir, chName .. ".lua"), body)
            local featFile = util.join(ctx.port_dir, "features.yaml")
            if fs.isfile(featFile) then
                fs.write(util.join(dstDir, "features.yaml"), assert(fs.read(featFile)))
            end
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
