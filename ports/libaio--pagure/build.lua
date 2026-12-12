-- Linux native asynchronous I/O library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.make {
    make = {
        source = "src",
        vars = function(ctx)
            local v = {
                prefix = ctx.prefix,
                CFLAGS = "-I. -O2 -fPIC -Wall",
            }
            local link = ctx.linkage and ctx.linkage() or nil
            if link == "static" then v.ENABLE_SHARED = "0" end
            return v
        end,
        install_target = "install",
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "aio" }
    },
}
