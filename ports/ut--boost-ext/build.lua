-- ut 2.3.1 -- gcpkg port definition.
-- Boost-ext UT single-header C++20 unit testing framework.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "include/boost/ut.hpp", dst = "boost/ut.hpp" },
          },
        include = "boost/ut.hpp",
        flags = {
            "-std=c++20",
          },
        license_files = {
            "LICENSE.md",
          },
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = {},
      binaries = {},
    },
}
