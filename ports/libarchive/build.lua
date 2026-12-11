-- libarchive 3.7.9 -- Layer L1 with a very wide L0 dependency surface:
-- zlib, bzip2, xz(lzma), zstd, lz4, openssl, expat, pcre2.
-- CMake's own FIND_PACKAGE() calls find them through CMAKE_PREFIX_PATH,
-- which gcpkg builds from every dependency manifest. No upstream patch.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libarchive",
    version = "3.7.9",
    description = "Multi-format archive and compression library",
    license = "BSD-2-Clause",
    homepage = "https://www.libarchive.org",
    source = {
        url = "https://github.com/libarchive/libarchive/releases/download/v3.7.9/libarchive-3.7.9.tar.gz",
        sha256 = "aa90732c5a6bdda52fda2ad468ac98d75be981c15dde263d7b5cf6af66fd009f",
        strip = 1,
    },
    dependencies = {
        "zlib--madler", "bzip2--sourceware", "xz--tukaani-project", "zstd--facebook", "lz4", "openssl", "expat--libexpat", "pcre2--pcre2project",
    },
    cmake = {
        defines = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "archive" },
    },
}
