-- stb-image-write 4e9b368 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "stb_image_write.h" } },
        include = "stb_image_write.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
