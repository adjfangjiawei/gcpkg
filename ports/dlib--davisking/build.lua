-- dlib 20.0.1 -- gcpkg port definition.
-- Static dlib with source-built JPEG/PNG/zlib; GUI/CUDA/BLAS/FFmpeg off.
-- License files are installed under share/doc/dlib by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")

return recipe.cmake {
    name = "dlib--davisking",
    version = "20.0.1",
    license = "BSL-1.0",
    homepage = "http://dlib.net/",
    description = "dlib static library using source-built JPEG/PNG/zlib ports, no GUI/CUDA/BLAS",
    source = { url = "https://codeload.github.com/davisking/dlib/tar.gz/refs/tags/v20.0.1", sha256 = "dab5b4ec4b68bd7dc128a1fb7900723f89d2da107e44cd5def7d38fc57252a9d", strip = 1 },
    dependencies = { "zlib--madler", "libjpeg-turbo", "libpng--pnggroup" },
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
