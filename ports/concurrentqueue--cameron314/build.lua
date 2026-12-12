-- concurrentqueue 1.0.4 -- gcpkg port definition.
-- Header-only lock-free queue; installs under include/concurrentqueue.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include/concurrentqueue",
        "@PREFIX@/include/concurrentqueue/moodycamel",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {},
      binaries = {},
    },
}
