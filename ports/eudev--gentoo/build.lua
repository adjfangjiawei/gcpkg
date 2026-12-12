-- eudev 3.3.0 -- gcpkg port definition.
-- Static libudev only; programs and optional host libraries are disabled.
-- License files are installed under share/doc/eudev by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")

return recipe.autotools {
    pre_build = function(ctx)
        local fs = require("gcpkg.fs")
        local util = require("gcpkg.util")
        if not fs.isfile(util.join(ctx.src, "configure")) then
            ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log })
        end
    end,
    autotools = {
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "udev" },
        binaries = {},
        link_flags = { "-lpthread", "-lrt", "-lm" },
    },
    post_install = function(ctx) helpers.license(ctx, { "COPYING" }) end,
}
