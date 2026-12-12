-- Pure build procedure for chromium/depot-tools (all static metadata lives in features.yaml).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local dst = util.join(ctx.prefix, "depot_tools")
        local bin = util.join(ctx.prefix, "bin")
        fs.mkdirs(dst)
        fs.mkdirs(bin)
        ctx.exec({ "cp", "-a", ctx.src .. "/.", dst }, { log = ctx.log })
        -- Create relocatable hermetic wrapper entrypoints in bin/ (zero hardcoded store paths).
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
                    "#!/bin/sh\nSELF_DIR=\"$(CDPATH= cd -- \"$(dirname -- \"$0\")\" && pwd)\"\nDEPOT_DIR=\"$SELF_DIR/../depot_tools\"\nexport DEPOT_TOOLS_UPDATE=%s\nexport PATH=\"$DEPOT_DIR:$PATH\"\nexec \"$DEPOT_DIR/%s\" \"$@\"\n",
                    autoUpdate, t))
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
