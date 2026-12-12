-- libass 0.17.5 -- gcpkg port definition.
-- Static subtitle renderer on source-built freetype/fribidi/harfbuzz/fontconfig.
-- License files are installed under share/doc/libass by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")

return recipe.meson {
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
