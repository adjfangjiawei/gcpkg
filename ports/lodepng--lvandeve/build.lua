-- lodepng master -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "lodepng--lvandeve",
    version = "master",
    license = "Zlib",
    homepage = "https://lodev.org/lodepng/",
    description = "Zero-dependency PNG encoder and decoder in C and C++",
    source = {
        url = "https://codeload.github.com/lvandeve/lodepng/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "lodepng.h" }, { src = "lodepng.cpp" } },
        include = "lodepng.h",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
