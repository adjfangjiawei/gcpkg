-- libtomcrypt 1.18.2 -- gcpkg port definition.
-- Hand-written lowercase makefile; `ltm` feature pulls libtommath.

local recipe = require("gcpkg.recipe")

return recipe.make {
    make = {
        vars = function(ctx) return { PREFIX = ctx.prefix } end,
        targets = function(ctx)
            local link = ctx.linkage and ctx.linkage() or "static"
            if link == "shared" then return { "all" } end
            return { "libtomcrypt.a" }
        end,
        install_target = "install",
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "tomcrypt",
      },
      binaries = {},
    },
}
