-- Linux capabilities library (POSIX.1e)
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.make {
    make = {
        source = "libcap",
        vars = function(ctx)
            local v = {
                prefix = ctx.prefix,
                lib = "lib",
            }
            local link = ctx.linkage and ctx.linkage() or nil
            if link == "shared" then v.SHARED = "yes"
            elseif link == "static" then v.SHARED = "no" end
            return v
        end,
        install_target = "install",
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "cap", "psx" },
      binaries = {}
    },
}
