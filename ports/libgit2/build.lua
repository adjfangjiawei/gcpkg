-- libgit2 1.9.1 -- gcpkg port definition.
-- libgit2; real bottom-up zlib dependency, no bundled zlib.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = function(ctx)
            local d = ctx.dep("zlib")
            local t = {}
            if d and d.prefix then t.ZLIB_ROOT = d.prefix end
            return t
        end,
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "git2",
      },
      binaries = {},
    },
}
