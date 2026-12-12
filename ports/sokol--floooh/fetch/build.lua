-- sokol-fetch master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "sokol_fetch.h" } },
        include = "sokol_fetch.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
