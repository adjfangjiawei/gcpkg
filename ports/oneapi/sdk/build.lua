-- oneapi/sdk 2025.0 -- external SDK / application registry port.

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
        env = "GCPKG_ONEAPI_HOME",
        alt_env = { "ONEAPI_ROOT" },
        default = "/opt/intel/oneapi",
        url = "https://www.intel.com/content/www/us/en/developer/tools/oneapi/base-toolkit-download.html",
        description = "Intel oneAPI Base Toolkit external SDK (MKL, IPP, DPC++ compiler)",
        probe = { "setvars.sh" },
        includes = { "mkl/latest/include", "ipp/latest/include" },
        libdirs = { "mkl/latest/lib", "ipp/latest/lib" },
        binaries = { "compiler/latest/bin" },
        libs = { "mkl_rt", "ipps", "ippi", "ippcore" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
