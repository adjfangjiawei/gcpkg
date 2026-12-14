-- cann 9.0.0 -- gcpkg port definition.
-- The .run installers are ~1-2 GB and licence-gated; point GCPKG_CANN_HOME (or ASCEND_HOME_PATH) at an installed toolkit.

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
        env = "GCPKG_CANN_HOME",
        default = "/usr/local/Ascend/ascend-toolkit/latest",
        url = "https://www.hiascend.com/developer/download/community/",
        description = "Huawei CANN Ascend toolkit (AscendCL / ops)",
        alt_env = {
            "ASCEND_HOME_PATH",
            "ASCEND_HOME",
          },
        probe = {
            "include/acl/acl.h",
          },
        includes = {
            "include",
          },
        libdirs = {
            "lib64",
          },
        binaries = {
            "bin",
          },
        libs = {
            "ascendcl",
          },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
