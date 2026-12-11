-- imagemagick--imagemagick 7.1.2-37 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "imagemagick--imagemagick",
    version = "7.1.2-37",
    license = "ImageMagick",
    homepage = "https://imagemagick.org",
    description = "ImageMagick digital image manipulation suite and MagickCore/MagickWand/Magick++ libraries",

    source = {
        url = "https://codeload.github.com/ImageMagick/ImageMagick/tar.gz/refs/tags/7.1.2-37",
        strip = 1,
    },
    dependencies = { "zlib--madler", "libpng--pnggroup", "libjpeg-turbo", "libtiff", "libwebp--webmproject", "freetype", "lcms2--mm2" },

    autotools = {
        configure_args = { "--disable-dependency-tracking", "--disable-openmp", "--without-x", "--without-perl", "--without-magick-plus-plus", "--disable-docs" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "MagickWand-7.Q16HDRI", "MagickCore-7.Q16HDRI" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-lm" },
    },
}
