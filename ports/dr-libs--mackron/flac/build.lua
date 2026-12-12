-- dr-flac master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "dr_flac.h" } },
        include = "dr_flac.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
