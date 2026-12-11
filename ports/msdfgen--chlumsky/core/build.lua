-- msdfgen-core 1.12.1 -- atomic msdfgen core SDF generator (zero deps!).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "msdfgen--chlumsky/core", version = "1.12.1", license = "MIT",
    homepage = "https://github.com/Chlumsky/msdfgen",
    description = "Atomic msdfgen core multi-channel signed distance field library (zero external deps)",
    source = { url = "https://codeload.github.com/Chlumsky/msdfgen/tar.gz/refs/tags/v1.12.1", strip = 1 },
    dependencies = {},
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "msdfgen-core" }, binaries = {} },
}
