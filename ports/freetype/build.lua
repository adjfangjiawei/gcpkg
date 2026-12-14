-- freetype 2.13.3 -- gcpkg port definition.
-- Font renderer on zlib, bzip2, libpng and brotli (all existing ports).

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
        defines = function(ctx)
          local enabled = ctx.features.enabled
          return {
            FT_DISABLE_ZLIB = enabled.zlib and "OFF" or "ON",
            FT_DISABLE_BZIP2 = enabled.bzip2 and "OFF" or "ON",
            FT_DISABLE_PNG = enabled.png and "OFF" or "ON",
            FT_DISABLE_BROTLI = enabled.brotli and "OFF" or "ON",
          }
        end,
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
        "@PREFIX@/include/freetype2",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "freetype",
      },
      binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
