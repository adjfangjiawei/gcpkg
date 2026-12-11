-- rtaudio 6.0.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "rtaudio--thestk",
    version = "6.0.1",
    license = "MIT",
    homepage = "https://www.music.mcgill.ca/~gary/rtaudio/",
    description = "Cross-platform C++ classes providing a common API for realtime audio I/O",
    source = {
        url = "https://codeload.github.com/thestk/rtaudio/tar.gz/refs/tags/6.0.1",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "rtaudio" },
        binaries = {},
    },
}
