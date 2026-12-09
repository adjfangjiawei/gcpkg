-- libyuv 1899 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "libyuv", version = "1899", license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/libyuv/libyuv/",
    description = "YUV color-space conversion, scaling, and rotation SIMD library",
    source = { git = "https://chromium.googlesource.com/libyuv/libyuv", ref = "main" },
    dependencies = {}, cmake = { defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "yuv" }, binaries = {} },
}
