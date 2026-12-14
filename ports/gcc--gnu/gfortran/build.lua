-- gcc--gnu/gfortran -- GNU Fortran compiler & libgfortran runtime (gcc-only shared default).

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
        env = "GCPKG_GFORTRAN_HOME",
        alt_env = { "GCC_ROOT", "GCPKG_GCC_HOME" },
        default = "/usr",
        url = "https://gcc.gnu.org/fortran/",
        description = "GNU Fortran compiler (install via apt install gfortran or set GCPKG_GFORTRAN_HOME)",
        probe = { "bin/gfortran" },
        includes = { "include" },
        libdirs = { "lib", "lib64", "lib/x86_64-linux-gnu" },
        binaries = { "bin" },
        libs = { "gfortran" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
