-- dr-mp3 master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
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
