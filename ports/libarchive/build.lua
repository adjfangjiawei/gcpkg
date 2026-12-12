-- libarchive 3.7.9 -- Layer L1 with a very wide L0 dependency surface:
-- zlib, bzip2, xz(lzma), zstd, lz4, openssl, expat, pcre2.
-- CMake's own FIND_PACKAGE() calls find them through CMAKE_PREFIX_PATH,
-- which gcpkg builds from every dependency manifest. No upstream patch.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "archive" },
    },
}
