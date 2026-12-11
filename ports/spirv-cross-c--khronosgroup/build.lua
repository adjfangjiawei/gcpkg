-- spirv-cross-c vulkan-sdk-1.3.296.0 -- atomic SPIRV-Cross spirv-cross-c component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "spirv-cross-c--khronosgroup", version = "vulkan-sdk-1.3.296.0", license = "Apache-2.0",
    homepage = "https://github.com/KhronosGroup/SPIRV-Cross",
    description = "SPIRV-Cross atomic C API wrapper library",
    source = { url = "https://codeload.github.com/KhronosGroup/SPIRV-Cross/tar.gz/refs/tags/vulkan-sdk-1.3.296.0", strip = 1 },
    dependencies = { "spirv-cross-glsl--khronosgroup", "spirv-cross-hlsl--khronosgroup", "spirv-cross-msl--khronosgroup", "spirv-cross-cpp--khronosgroup", "spirv-cross-reflect--khronosgroup" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "spirv-cross-core", "spirv-cross-glsl", "spirv-cross-hlsl", "spirv-cross-msl", "spirv-cross-cpp", "spirv-cross-reflect" }) do
            fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ".a"))
            fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ".so"))
        end
    end,
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/spirv_cross" }, libdirs = { "@LIBDIR@" }, libs = { "spirv-cross-c" }, binaries = {} },
}
