-- SPIRV-Cross 1.4.304 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "spirv-cross",
    version = "1.4.304",
    license = "Apache-2.0",
    homepage = "https://github.com/KhronosGroup/SPIRV-Cross",
    description = "Tool and library for parsing and converting SPIR-V to other shader languages",
    source = {
        url = "https://codeload.github.com/KhronosGroup/SPIRV-Cross/tar.gz/refs/tags/vulkan-sdk-1.4.304.0",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/spirv_cross" },
        libdirs = { "@LIBDIR@" },
        libs = { "spirv-cross-c", "spirv-cross-glsl", "spirv-cross-hlsl", "spirv-cross-msl", "spirv-cross-core" },
        binaries = { "@PREFIX@/bin" },
    },
}
