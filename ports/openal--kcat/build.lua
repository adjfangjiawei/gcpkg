-- openal 1.25.2 -- gcpkg port definition.
-- OpenAL Soft static library; SDL3/ALSA backends use source-built ports.
-- License files are installed under share/doc/openal by gcpkg.port_helpers.
local util = require("gcpkg.util")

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
            }
            if ctx.dep("sdl3") then
                local sdl = helpers.dep_prefix(ctx, "sdl3--libsdl-org")
                d.SDL3_DIR = util.join(sdl, "lib", "cmake", "SDL3")
            end
            if ctx.dep("alsa-lib") then
                local alsa = helpers.lib_file(ctx, "alsa-lib", "asound")
                d.ALSA_INCLUDE_DIR = helpers.dep_include(ctx, "alsa-lib")
                d.ALSA_INCLUDE_DIRS = helpers.dep_include(ctx, "alsa-lib")
                d.ALSA_LIBRARY = alsa
                d.ALSA_LIBRARIES = alsa
            end
            local link = ctx.linkage and ctx.linkage() or nil
            if link == "shared" then d.LIBTYPE = "SHARED"
            elseif link == "static" then d.LIBTYPE = "STATIC" end
            return d
        end,
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/AL" },
        libdirs = { "@LIBDIR@" },
        libs = { "openal" },
        binaries = {},
        defines = { "AL_LIBTYPE_STATIC" },
        link_flags = { "-lasound", "-lSDL3", "-ldl", "-lpthread", "-lstdc++", "-lm" },
    },
    post_install = function(ctx)
        helpers.license(ctx, { "COPYING", "fmt-11.2.0/LICENSE", "gsl/LICENSE" })
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
