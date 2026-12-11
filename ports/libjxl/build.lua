-- libjxl 0.11.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libjxl",
    version = "0.11.1",
    license = "BSD-3-Clause",
    homepage = "https://github.com/libjxl/libjxl",
    description = "JPEG XL image format reference implementation",
    source = {
        url = "https://codeload.github.com/libjxl/libjxl/tar.gz/refs/tags/v0.11.1",
        strip = 1,
    },
    dependencies = { "brotli--google", "highway--google", "lcms2--mm2" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "jxl", "jxl_threads", "jxl_cms" },
        binaries = { "@PREFIX@/bin" },
    },
}
