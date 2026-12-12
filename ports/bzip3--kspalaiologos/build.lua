-- bzip3 1.4.0 -- gcpkg port definition.
-- bzip3 compression; static libbz3 without apps or native tuning.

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
        "bzip3",
      },
      binaries = {},
      link_flags = {},
    },
    post_install = function(ctx)
        local fs = require("gcpkg.fs")
        local util = require("gcpkg.util")
        local doc = util.join(ctx.prefix, "share", "doc", "bzip3")
        fs.mkdirs(doc)
            ctx.exec({ "cp", "-a", util.join(ctx.src, "LICENSE"), doc }, { log = ctx.log })
            ctx.exec({ "cp", "-a", util.join(ctx.src, "libsais-LICENSE"), doc }, { log = ctx.log })
    end,
}
