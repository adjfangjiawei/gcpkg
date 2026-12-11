-- rtmidi 6.0.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "rtmidi--thestk",
    version = "6.0.0",
    license = "MIT",
    homepage = "https://www.music.mcgill.ca/~gary/rtmidi/",
    description = "Cross-platform C++ classes providing a common API for realtime MIDI I/O",
    source = {
        url = "https://codeload.github.com/thestk/rtmidi/tar.gz/refs/tags/6.0.0",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "rtmidi" },
        binaries = {},
    },
}
