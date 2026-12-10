-- msdfgen 1.12.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "msdfgen",
    version = "1.12.1",
    license = "MIT",
    homepage = "https://github.com/Chlumsky/msdfgen",
    description = "Multi-channel signed distance field generator for crisp vector font/shape rendering",
    source = {
        url = "https://codeload.github.com/Chlumsky/msdfgen/tar.gz/refs/tags/v1.12.1",
        strip = 1,
    },
    dependencies = { "freetype", "libpng" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "msdfgen-ext", "msdfgen-core" },
        binaries = {},
    },
}
