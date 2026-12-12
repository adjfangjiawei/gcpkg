-- redpanda 26.2.2 -- gcpkg port definition.
-- C++/Seastar monorepo; declared with its CMake entry point. Full build additionally needs clang, Seastar deps and Rust toolchain on the host.


local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {},
      binaries = {
        "@PREFIX@/bin",
      },
    },
}
