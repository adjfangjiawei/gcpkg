-- dahuaplayer 3.044.0000000.1 -- gcpkg port definition.
-- Proprietary binary SDK from Dahua's support portal (official SHA256 of the Linux64 V3.044 bundle is published there). No anonymous download, no recompilation.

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
        env = "GCPKG_DAHUAPLAYER_HOME",
        default = "/opt/dahua/playsdk",
        url = "https://www.dahuatech.com/service/downloadlists/837.html",
        description = "Dahua PlaySDK / dhplay proprietary playback library",
        alt_env = {
            "DAHUA_PLAYSDK_HOME",
          },
        probe = {
            "include/dhplay.h",
          },
        includes = {
            "include",
          },
        libdirs = {
            "lib",
          },
        binaries = {},
        libs = {
            "dhplay",
          },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
