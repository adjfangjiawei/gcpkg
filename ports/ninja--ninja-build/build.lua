-- Pure build procedure for ninja--ninja-build (all static metadata in features.yaml).
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")
local channels = require("gcpkg.channels")

local CHANNEL_PACKAGES = {
    apt = "ninja-build",
    dnf = "ninja-build",
    brew = "ninja",
    pacman = "ninja",
}

local portDef = recipe.cmake {
    cmake = {
        defines = { CMAKE_INSTALL_LIBDIR = "lib" },
        args = {},
    },
    exports = {
        includes = {}, libdirs = {}, libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}

local cmakeBuild = portDef.build
portDef.build = function(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    local osCh = channels.selected_os_feature(on, ctx.ports)
    if osCh then
        local res = channels.install_pkg(osCh, CHANNEL_PACKAGES, {
            store = ctx.store, roots = ctx.ports, ctx = ctx,
            exec = ctx.exec, log = ctx.log, env = ctx.env,
        })
        return {
            scope = "system",
            system_effects = res.system_effects or { tostring(osCh) .. ":ninja" },
            includes = {}, libdirs = {}, libs = {},
            binaries = { util.join(res.prefix or "/usr", "bin") },
        }
    end
    return cmakeBuild(ctx)
end

return portDef
