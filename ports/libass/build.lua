-- libass 0.17.5 -- gcpkg port definition.
-- Static subtitle renderer on source-built freetype/fribidi/harfbuzz/fontconfig.
-- License files are installed under share/doc/libass by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")

return recipe.meson {
    name = "libass",
    version = "0.17.5",
    license = "ISC",
    homepage = "https://github.com/libass/libass",
    description = "libass static subtitle renderer on source-built font/shaping ports",
    source = { url = "https://codeload.github.com/libass/libass/tar.gz/refs/tags/0.17.5", sha256 = "fa286fc9ee1ba3b932703a3df7b8474d01dc8abe29ec69b6fa68781dc4bf7acc", strip = 1 },
    dependencies = { "meson--mesonbuild", "freetype", "fribidi", "harfbuzz", "fontconfig--freedesktop", "expat--libexpat",
                     "bzip2--sourceware", "brotli--google", "libpng--pnggroup", "zlib--madler" },
    pre_build = function(ctx) helpers.restrict_pkgconfig(ctx) end,
    meson = {
        options = {},
        auto_features = "disabled",
        buildtype = "release",
        wrap_mode = "nodownload",
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ass" },
        binaries = {},
        link_flags = { "-lfreetype", "-lfribidi", "-lharfbuzz", "-lfontconfig",
                       "-lexpat", "-lz", "-lbz2", "-lbrotlidec", "-lbrotlienc",
                       "-lpng16", "-lm", "-lpthread", "-ldl" },
    },
    post_install = function(ctx) helpers.license(ctx, { "COPYING" }) end,
}
