-- cv-cuda 0.19.0 -- gcpkg port definition.
-- CV-CUDA needs the local CUDA toolkit ('nvidia' SDK port).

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
            CMAKE_CUDA_COMPILER_FORCED = "TRUE",
            CMAKE_CUDA_COMPILER_WORKS = "TRUE",
            CMAKE_CUDA_FLAGS = "-allow-unsupported-compiler",
            CMAKE_CUDA_ARCHITECTURES = "80",
        },
        args = {},
    },
    exports = function(ctx)
        local fs = ctx.fs
        local util = require("gcpkg.util")
        local libdirs = { "@LIBDIR@" }
        local ma = util.join(ctx.prefix, "lib", "x86_64-linux-gnu")
        if fs.isdir(ma) then libdirs[#libdirs + 1] = ma end
        local maArm = util.join(ctx.prefix, "lib", "aarch64-linux-gnu")
        if fs.isdir(maArm) then libdirs[#libdirs + 1] = maArm end
        return {
            includes = { "@PREFIX@/include" },
            libdirs = libdirs,
            libs = { "cvcuda", "nvcv_types" },
            binaries = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
