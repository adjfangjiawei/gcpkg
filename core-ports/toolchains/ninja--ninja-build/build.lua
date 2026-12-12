-- Pure build procedure for ninja--ninja-build (all static metadata in features.yaml).
-- Invokes toolchains/cmake--kitware[binary] directly with `-G "Unix Makefiles"` so
-- ninja has ZERO dependency cycle with `systems/cmake`.
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local channels = require("gcpkg.channels")

local CHANNEL_PACKAGES = {
    apt = "ninja-build",
    dnf = "ninja-build",
    brew = "ninja",
    pacman = "ninja",
}

return recipe.define {
    build = function(ctx)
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
        local cmakeDep = ctx.dep("toolchains/cmake--kitware") or ctx.dep("cmake--kitware")
        local cmakeBin = "cmake"
        if cmakeDep and cmakeDep.prefix then
            local cand = util.join(cmakeDep.prefix, "bin", gcpkg.sys.os() == "windows" and "cmake.exe" or "cmake")
            if fs.isfile(cand) then cmakeBin = cand end
        end
        local gen = (gcpkg.sys.os() == "windows") and "MinGW Makefiles" or "Unix Makefiles"
        local cfgCmd = {
            cmakeBin, "-S", ctx.src, "-B", ctx.build_dir,
            "-G", gen,
            "-DCMAKE_BUILD_TYPE=Release",
            "-DCMAKE_INSTALL_PREFIX=" .. ctx.prefix,
            "-DCMAKE_INSTALL_LIBDIR=lib",
            "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
        }
        for _, a in ipairs(ctx.all_args({})) do
            cfgCmd[#cfgCmd + 1] = a
        end
        ctx.exec(cfgCmd, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ cmakeBin, "--build", ctx.build_dir, "--parallel", tostring(ctx.jobs) }, { cwd = ctx.build_dir, log = ctx.log })
        ctx.exec({ cmakeBin, "--install", ctx.build_dir }, { cwd = ctx.build_dir, log = ctx.log })
        local compdb = util.join(ctx.build_dir, "compile_commands.json")
        return {
            includes = {}, libdirs = {}, libs = {},
            binaries = { util.join(ctx.prefix, "bin") },
            compdb_files = fs.isfile(compdb) and { compdb } or {},
        }
    end,
    exports = {
        includes = {}, libdirs = {}, libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
