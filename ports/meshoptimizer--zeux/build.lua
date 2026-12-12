-- meshoptimizer v0.22 -- gcpkg port definition.
-- Mesh optimization; static library and public header only.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = { CMAKE_BUILD_TYPE = "Release", CMAKE_INSTALL_LIBDIR = "lib" },
        args = {},
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = {
        "meshoptimizer",
      },
      binaries = {},
      link_flags = {},
    },
    post_install = function(ctx)
        local fs = require("gcpkg.fs")
        local util = require("gcpkg.util")
        local doc = util.join(ctx.prefix, "share", "doc", "meshoptimizer")
        fs.mkdirs(doc)
            ctx.exec({ "cp", "-a", util.join(ctx.src, "LICENSE.md"), doc }, { log = ctx.log })
    end,
}
