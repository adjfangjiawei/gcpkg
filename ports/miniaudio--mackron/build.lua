-- miniaudio 0.11.21 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "miniaudio--mackron",
    version = "0.11.21",
    license = "MIT-0 OR Unlicense",
    homepage = "https://miniaud.io",
    description = "Single-file audio playback, capture, decoding, and DSP library in C",
    source = {
        url = "https://codeload.github.com/mackron/miniaudio/tar.gz/refs/tags/0.11.21",
        strip = 1,
    },
    dependencies = {},
    headers = { { src = "miniaudio.h", dst = "include/miniaudio.h" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
