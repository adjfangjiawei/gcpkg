-- libsndfile 1.2.2 -- gcpkg port definition.
-- Widest new chain: libogg + libvorbis + opus + flac -> libsndfile.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libsndfile",
    version = "1.2.2",
    license = "LGPL-2.1",
    homepage = "https://github.com/libsndfile/libsndfile",
    description = "Audio file I/O on Ogg/Vorbis/Opus/FLAC",
    source = {
        url = "https://codeload.github.com/libsndfile/libsndfile/tar.gz/refs/tags/1.2.2",
        sha256 = "ffe12ef8add3eaca876f04087734e6e8e029350082f3251f565fa9da55b52121",
        strip = 1,
    },
    dependencies = {
        "libogg--xiph",
        "libvorbis--xiph",
        "opus--xiph",
        "flac--xiph",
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
        "sndfile",
      },
      binaries = {},
    },
}
