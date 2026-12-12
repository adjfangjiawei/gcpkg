-- sokol-audio master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "sokol_audio.h" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
