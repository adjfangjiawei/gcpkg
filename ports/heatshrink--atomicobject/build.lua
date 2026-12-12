-- heatshrink 0.4.1 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "heatshrink_common.h" }, { src = "heatshrink_config.h" }, { src = "heatshrink_decoder.h" }, { src = "heatshrink_encoder.h" }, { src = "heatshrink_decoder.c" }, { src = "heatshrink_encoder.c" } },
        include = "heatshrink_decoder.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
