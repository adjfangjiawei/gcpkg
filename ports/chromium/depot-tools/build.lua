-- Pure build procedure for chromium/depot-tools (all static metadata lives in features.yaml).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local fs = ctx.fs
        local _spec = (function()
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
