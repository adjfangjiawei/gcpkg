-- micro-ecc 1.1 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "micro-ecc--kmackay",
    version = "1.1",
    license = "BSD-2-Clause",
    homepage = "https://github.com/kmackay/micro-ecc",
    description = "Small and fast ECDH and ECDSA implementation for 8-bit, 32-bit, and 64-bit processors",
    source = {
        url = "https://codeload.github.com/kmackay/micro-ecc/tar.gz/refs/tags/v1.1",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "uECC.h" }, { src = "uECC.c" }, { src = "types.h" }, { src = "curve-specific.inc" }, { src = "uECC_vli.h" } },
        include = "uECC.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
