-- asio asio-1-34-2 -- gcpkg port definition.
-- Standalone Asio; no Boost required, probe uses -pthread.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "asio/include/asio.hpp", dst = "asio.hpp" },
            { src = "asio/include/asio", dst = "asio" },
          },
        include = "asio.hpp",
        flags = {
            "-std=c++17",
            "-pthread",
          },
        license_files = {
            "asio/LICENSE_1_0.txt",
          },
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = {},
      binaries = {},
    },
}
