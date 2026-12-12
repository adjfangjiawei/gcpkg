-- folly 2026.10.26.00 -- gcpkg port definition.
-- Wide dependency surface: reuses the existing gcpkg L0 chain (cmake, openssl, zlib, zstd, lz4, bzip2). boost/glog/gflags/fmt/double-conversion/libevent come from the host pkgconfig backend.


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
      libs = {
        "folly",
      },
      binaries = {},
    },
}
