-- depot-tools -- official Chromium depot_tools toolchain port (gclient, fetch, autoninja, siso, cipd, vpython3, git-cl).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "chromium/depot-tools",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://commondatastorage.googleapis.com/chrome-infra-docs/flat/depot_tools/docs/html/depot_tools.html",
    description = "Chromium depot_tools toolchain (gclient, fetch, autoninja, siso, cipd, vpython3, git-cl, roll-dep)",
    source = {
        url = "https://chromium.googlesource.com/chromium/tools/depot_tools/+archive/refs/heads/main.tar.gz",
        strip = 0,
    },
    dependencies = { "ninja--ninja-build", "gn--timniederhausen" },
    build = function(ctx)
        local dst = util.join(ctx.prefix, "depot_tools")
        local bin = util.join(ctx.prefix, "bin")
        fs.mkdirs(dst)
        fs.mkdirs(bin)
        ctx.exec({ "cp", "-a", ctx.src .. "/.", dst }, { log = ctx.log })
        -- Create clean hermetic wrapper entrypoints in bin/ with DEPOT_TOOLS_UPDATE configurable
        local autoUpdate = ctx.option("auto_update", false) and "1" or "0"
        local tools = {
            "gclient", "fetch", "autoninja", "siso", "cipd",
            "vpython3", "git-cl", "roll-dep", "gdep", "gsutil.py",
        }
        for _, t in ipairs(tools) do
            local target = util.join(dst, t)
            if fs.isfile(target) then
                ctx.exec({ "chmod", "+x", target }, { log = ctx.log, check = false })
                local wrap = util.join(bin, t)
                fs.write(wrap, string.format(
                    "#!/bin/sh\nexport DEPOT_TOOLS_UPDATE=%s\nexport PATH=\"%s:$PATH\"\nexec \"%s\" \"$@\"\n",
                    autoUpdate, dst, target))
                ctx.exec({ "chmod", "755", wrap }, { log = ctx.log })
            end
        end
        return {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = { bin, dst },
        }
    end,
}
