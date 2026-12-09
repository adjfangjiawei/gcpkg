-- civetweb v1.16 -- gcpkg port definition.
-- Embeddable web server; static C and C++ wrappers, SSL/tests/tools off.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "civetweb",
    version = "v1.16",
    license = "MIT",
    homepage = "https://github.com/civetweb/civetweb",
    description = "Embeddable C/C++ web server library",
    source = {
        url = "https://codeload.github.com/civetweb/civetweb/tar.gz/refs/tags/v1.16",
        sha256 = "f0e471c1bf4e7804a6cfb41ea9d13e7d623b2bcc7bc1e2a4dd54951a24d60285",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = { CMAKE_INSTALL_LIBDIR = "lib" },
        args = {},
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = {
        "civetweb-cpp",
        "civetweb",
      },
      binaries = {},
      link_flags = {
        "-pthread",
      },
    },
    post_install = function(ctx)
        local fs = require("gcpkg.fs")
        local util = require("gcpkg.util")
        local doc = util.join(ctx.prefix, "share", "doc", "civetweb")
        fs.mkdirs(doc)
            ctx.exec({ "cp", "-a", util.join(ctx.src, "LICENSE.md"), doc }, { log = ctx.log })
    end,
}
