-- cmake 3.31.6 -- unified binary/source CMake tool port.
-- Select installation mode via features:
--   `binary` (default): official prebuilt Kitware binary release (fast 2s install)
--   `source`          : compiled from upstream source via ./bootstrap + make
-- Both modes coexist side by side in the same store with distinct variant keys.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local net = require("gcpkg.net")

return {
    name = "cmake--kitware",
    version = "3.31.6",
    description = "CMake build system (unified binary/source port; select via features binary|source)",
    license = "BSD-3-Clause",
    homepage = "https://cmake.org",
    dependencies = {},
    build = function(ctx)
        local ver = ctx.version or "3.31.6"
        local majMin = ver:match("^(%d+%.%d+)") or "3.31"
        if ctx.features and ctx.features.enabled and ctx.features.enabled["binary"] then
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
            fs.mkdirs(ctx.prefix)
            ctx.exec({ "cp", "-a", binDir .. "/.", ctx.prefix }, { log = ctx.log })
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
            includes = { ctx.prefix .. "/include" },
            libdirs = { ctx.prefix .. "/lib" },
            libs = {},
            binaries = { ctx.prefix .. "/bin" },
        }
    end,
}
