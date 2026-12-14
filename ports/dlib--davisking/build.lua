-- dlib 20.0.1 -- gcpkg port definition.
-- Static dlib with source-built JPEG/PNG/zlib; GUI/CUDA/BLAS/FFmpeg off.
-- License files are installed under share/doc/dlib by gcpkg.port_helpers.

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
        local helpers = ctx.use("plugins/recipe").helpers
        local _spec = (function()
return recipe.cmake {
    pre_build = function(ctx) helpers.restrict_pkgconfig(ctx) end,
    cmake = {
        generator = "Ninja",
        defines = function(ctx)
            local d = {
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_PREFIX_PATH = helpers.cmake_prefix(ctx),
                CMAKE_POSITION_INDEPENDENT_CODE = "ON",
            }
            if ctx.dep("libjpeg-turbo") then
                local jpeg = helpers.lib_file(ctx, "libjpeg-turbo", "jpeg")
                d.JPEG_LIBRARY = jpeg
                d.JPEG_LIBRARIES = jpeg
                d.JPEG_INCLUDE_DIR = helpers.dep_include(ctx, "libjpeg-turbo")
            end
            if ctx.dep("libpng") then
                local png = helpers.lib_file(ctx, "libpng", "png16")
                local z = ctx.dep("zlib") and helpers.lib_file(ctx, "zlib", "z") or nil
                d.PNG_LIBRARY = png
                d.PNG_LIBRARIES = z and (png .. ";" .. z) or png
                d.PNG_INCLUDE_DIR = helpers.dep_include(ctx, "libpng")
                d.PNG_INCLUDE_DIRS = helpers.dep_include(ctx, "libpng")
            end
            if ctx.dep("zlib") then
                local z = helpers.lib_file(ctx, "zlib", "z")
                d.ZLIB_LIBRARY = z
                d.ZLIB_LIBRARIES = z
                d.ZLIB_INCLUDE_DIR = helpers.dep_include(ctx, "zlib")
            end
            return d
        end,
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "dlib" },
        binaries = {},
        link_flags = { "-ljpeg", "-lpng16", "-lz", "-lpthread", "-ldl", "-lm" },
    },
    post_install = function(ctx) helpers.license(ctx, { "LICENSE.txt" }) end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
