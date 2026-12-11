-- dr-wav master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "dr-libs--mackron/wav",
    version = "master",
    license = "MIT-0 OR Unlicense",
    homepage = "https://github.com/mackron/dr_libs",
    description = "Single-file WAV audio decoder and encoder (atomic component of dr-libs)",
    source = {
        url = "https://codeload.github.com/mackron/dr_libs/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "dr_wav.h" } },
        include = "dr_wav.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
