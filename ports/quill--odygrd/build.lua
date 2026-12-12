-- quill 13.1.0 -- gcpkg port definition.
-- Header-only low-latency asynchronous logging; probe links pthread.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "include/quill", dst = "quill" },
          },
        include = "quill/Backend.h",
        flags = {
            "-std=c++17",
            "-pthread",
          },
        license_files = {
            "LICENSE",
          },
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = {},
      binaries = {},
    },
}
