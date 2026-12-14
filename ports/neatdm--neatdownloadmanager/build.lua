-- neatdm--neatdownloadmanager 1.4 -- external SDK / application registry port.

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    probe_binding = function(ctx)
        return ctx.use("plugins/channels/external").probe_binding(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
    end,
    build = function(ctx)
        local external = ctx.use("plugins/channels/external")
        local _spec = (function()
return external.declare {
    sdk = {
        env = "GCPKG_NEATDM_HOME",
        alt_env = {},
        default = "C:/Program Files (x86)/Neat Download Manager",
        url = "https://www.neatdownloadmanager.com/index.php/en/",
        description = "Neat Download Manager lightweight multi-connection HTTP/HTTPS download accelerator",
        probe = { "NeatDM.exe" },
        includes = {},
        libdirs = {},
        binaries = { "." },
        libs = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
