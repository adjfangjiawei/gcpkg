-- lzo 2.10 -- gcpkg port definition.
-- LZO real-time compression library; CMake static build.
--
-- R20: platform facts (byte order, sizeof, headers, functions) are NOT
-- hardcoded here.  gcpkg probes the active triplet ONCE at the start of each
-- install task and injects that one shared fact table into every port's
-- short-circuited check_* macros.  Switching triplet / OS / CPU needs no port
-- edit: user settings in <store>/.gcpkg/config.yaml (facts:) win over probes,
-- and the probe itself adapts to the selected compiler.  Zero library probes.
--
-- NOTE: static/shared are mutually exclusive build shapes, not features; the
-- functional feature gates are reviewed port-by-port starting from P1.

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
        defines = { CMAKE_BUILD_TYPE = "Release", CMAKE_INSTALL_LIBDIR = "lib" },
        args = {},
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "lzo2" },
      binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
