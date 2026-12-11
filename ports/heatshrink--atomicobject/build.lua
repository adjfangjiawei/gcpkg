-- heatshrink 0.4.1 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "heatshrink--atomicobject",
    version = "0.4.1",
    license = "ISC",
    homepage = "https://github.com/atomicobject/heatshrink",
    description = "Data compression library for embedded/real-time systems using LZSS",
    source = {
        url = "https://codeload.github.com/atomicobject/heatshrink/tar.gz/refs/tags/v0.4.1",
        strip = 1,
    },
    dependencies = {  },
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
