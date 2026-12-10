-- soundtouch 2.3.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "soundtouch",
    version = "2.3.3",
    license = "LGPL-2.1",
    homepage = "https://www.surina.net/soundtouch/",
    description = "Open-source audio processing library for changing tempo, pitch, and playback rate",
    source = {
        url = "https://codeberg.org/soundtouch/soundtouch/archive/2.3.3.tar.gz",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "SoundTouch" },
        binaries = {},
    },
}
