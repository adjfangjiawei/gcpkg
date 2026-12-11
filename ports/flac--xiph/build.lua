-- flac 1.4.3 -- gcpkg port definition.
-- FLAC codec on libogg.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "flac--xiph",
    version = "1.4.3",
    license = "BSD-3-Clause",
    homepage = "https://xiph.org/flac/",
    description = "Free Lossless Audio Codec on libogg",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/xiph/flac/tar.gz/refs/tags/1.4.3",
        sha256 = "0a4bb82a30609b606650d538a804a7b40205366ce8fc98871b0ecf3fbb0611ee",
        strip = 1,
    },
    dependencies = {
        "libogg--xiph",
      },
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
        "FLAC",
      },
      link_flags = {
        "-lm",
      },
      binaries = {},
    },
}
