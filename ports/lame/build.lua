-- lame 3.100 -- gcpkg port definition.
-- Static MP3 encoder; frontend, decoder, GTK and shared library disabled.
-- License files are installed under share/doc/lame by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")

return recipe.autotools {
    autotools = {
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "mp3lame" },
        binaries = {},
        link_flags = { "-lm" },
    },
    post_install = function(ctx) helpers.license(ctx, { "LICENSE", "COPYING" }) end,
}
