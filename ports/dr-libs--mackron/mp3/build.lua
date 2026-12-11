-- dr-mp3 master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "dr-libs--mackron/mp3",
    version = "master",
    license = "MIT-0 OR Unlicense",
    homepage = "https://github.com/mackron/dr_libs",
    description = "Single-file MP3 audio decoder (atomic component of dr-libs)",
    source = {
        url = "https://codeload.github.com/mackron/dr_libs/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "dr_mp3.h" } },
        include = "dr_mp3.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
