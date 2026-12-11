-- openal 1.25.2 -- gcpkg port definition.
-- OpenAL Soft static library; SDL3/ALSA backends use source-built ports.
-- License files are installed under share/doc/openal by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "openal--kcat",
    version = "1.25.2",
    license = "LGPL-2.0-or-later",
    homepage = "https://openal-soft.org/",
    description = "OpenAL Soft static library with source-built SDL3/ALSA backends and Wave/Null",
    source = { url = "https://codeload.github.com/kcat/openal-soft/tar.gz/refs/tags/1.25.2", sha256 = "fb27e5839aa11f0e5b9d33756965291fad5d6909ab928ea1f796f4a1a6877894", strip = 1 },
    dependencies = { "sdl3--libsdl-org", "alsa-lib--alsa-project" },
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
