-- IP Virtual Server administration utility (Linux IPVS)
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.make {
    make = {
        vars = function(ctx) return {
              BUILD_ROOT = ctx.prefix,
              INCLUDE = '-I' .. table.concat(ctx.includes or {}, ' -I'),
              LIBS = "-lpopt -lnl-genl-3 -lnl-3"
            } end,
        targets = {},
        install_target = "install",
        jobs = 1,
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      binaries = { "@PREFIX@/sbin" }
    },
}
