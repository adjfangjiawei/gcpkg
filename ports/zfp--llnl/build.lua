-- ZFP 1.0.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "zfp--llnl", version = "1.0.1", license = "BSD-3-Clause",
    homepage = "https://zfp.io",
    description = "Compressed floating-point and integer arrays for scientific computing",
    source = { url = "https://codeload.github.com/LLNL/zfp/tar.gz/refs/tags/1.0.1", strip = 1 },
    dependencies = {}, cmake = { defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "zfp" }, binaries = { "@PREFIX@/bin" } },
}
