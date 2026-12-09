-- portaudio 19.7.0 -- gcpkg port definition.
-- Portable audio I/O; `alsa` feature pulls the alsa-lib port.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "portaudio",
    version = "19.7.0",
    license = "MIT",
    homepage = "https://www.portaudio.com",
    description = "Cross-platform audio I/O library",
    source = {
        url = "https://codeload.github.com/PortAudio/portaudio/tar.gz/refs/tags/v19.7.0",
        sha256 = "5af29ba58bbdbb7bbcefaaecc77ec8fc413f0db6f4c4e286c40c3e1b83174fa0",
        strip = 1,
    },
    dependencies = {},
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
        "portaudio",
      },
      binaries = {},
    },
}
