-- imagemagick--imagemagick 7.1.2-37 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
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
