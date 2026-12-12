-- Pure build procedure for cmake--kitware (all static metadata in features.yaml).
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local net = require("gcpkg.net")
local channels = require("gcpkg.channels")

local CHANNEL_PACKAGES = {
    apt = "cmake",
    dnf = "cmake",
    brew = "cmake",
    pacman = "cmake",
}

return {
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
                system_effects = res.system_effects or { tostring(osCh) .. ":cmake" },
                includes = {},
                libdirs = {},
                libs = {},
                binaries = { util.join(res.prefix or "/usr", "bin") },
            }
        end

        local ver = assert(ctx.version, "cmake--kitware: missing version in features.yaml")
        local majMin = ver:match("^(%d+%.%d+)") or "3.31"
        if on["binary"] then
            local osName = (ctx.os or "linux"):lower()
            local arch = ctx.arch or "x86_64"
            local binUrl
            if osName == "darwin" or osName == "macos" then
                binUrl = string.format("https://github.com/Kitware/CMake/releases/download/v%s/cmake-%s-macos-universal.tar.gz", ver, ver)
            else
                binUrl = string.format("https://github.com/Kitware/CMake/releases/download/v%s/cmake-%s-linux-%s.tar.gz", ver, ver, arch)
            end
            local binDir = util.join(ctx.build_dir, "cmake-binary")
            net.prepare({ url = binUrl, strip = 1 }, binDir, {
                cache_dir = util.join(ctx.store.root, "cache"),
                log = ctx.log,
            })
            if fs.isdir(ctx.prefix) then fs.rm(ctx.prefix) end
            fs.mkdirs(util.dirname(ctx.prefix))
            ctx.exec({ "mv", binDir, ctx.prefix }, { log = ctx.log })
            return {
                includes = {},
                libdirs = {},
                libs = {},
                binaries = { util.join(ctx.prefix, "bin") },
            }
        end

        local srcUrl = string.format("https://cmake.org/files/v%s/cmake-%s.tar.gz", majMin, ver)
        net.prepare({ url = srcUrl, strip = 1 }, ctx.src, {
            cache_dir = util.join(ctx.store.root, "cache"),
            log = ctx.log,
        })

        local opt = ctx.options or {}
        local mopts = ctx.manifest_options or {}
        local j = tostring(ctx.jobs or 4)
        local baseArgs = { "--prefix=" .. ctx.prefix, "--parallel=" .. j }
        local bootArgs = util.concat({ "./bootstrap" }, ctx.all_args(baseArgs))
        ctx.exec(bootArgs, { cwd = ctx.src, log = ctx.log })
        local vars = util.merge(mopts.vars or {}, mopts.override_vars or {}, opt.vars or {})
        local makeVars = {}
        for _, k in ipairs(util.keys(vars)) do makeVars[#makeVars + 1] = k .. "=" .. tostring(vars[k]) end
        ctx.exec(util.concat({ "make", "-j" .. j }, makeVars, opt.targets or {}), { cwd = ctx.src, log = ctx.log })
        ctx.exec(util.concat({ "make", opt.install_target or "install" }, makeVars), { cwd = ctx.src, log = ctx.log })
        return {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = { util.join(ctx.prefix, "bin") },
        }
    end,
}
