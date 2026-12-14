-- suitesparse 7.14.1 -- Suite of sparse matrix algorithms (AMD, CAMD, COLAMD, CHOLMOD, UMFPACK, SPQR).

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
        local recipe = ctx.use("plugins/recipe")
        local _spec = (function()
return recipe.cmake {
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            BUILD_STATIC_LIBS = "ON",
            SUITESPARSE_DEMOS = "OFF",
            SUITESPARSE_USE_CUDA = "OFF",
            SUITESPARSE_USE_OPENMP = "OFF",
            SUITESPARSE_USE_FORTRAN = "OFF",
            SUITESPARSE_ENABLE_PROJECTS = "suitesparse_config;amd;btf;camd;ccolamd;colamd;cholmod;cxsparse;klu;ldl;umfpack;spqr",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/suitesparse" },
        libdirs = { "@LIBDIR@" },
        libs = { "umfpack", "spqr", "cholmod", "klu", "btf", "cxsparse", "ldl", "ccolamd", "colamd", "camd", "amd", "suitesparseconfig" },
        link_flags = { "-lm", "-lpthread" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
