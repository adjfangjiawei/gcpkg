-- audio-codecs-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/audio-codecs",
    version = "1.0.0",
    license = "BSD-3-Clause",
    homepage = "https://xiph.org",
    description = "Modular umbrella bundle for audio codecs and I/O (opus, flac, libogg, libvorbis, lame, speex, soxr, miniaudio, dr-libs, minimp3)",
    dependencies = {  },
}
