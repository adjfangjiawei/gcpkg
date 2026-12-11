-- tinygltf 2.9.5 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "tinygltf--syoyo",
    version = "2.9.5",
    license = "MIT",
    homepage = "https://github.com/syoyo/tinygltf",
    description = "Header-only C++11 glTF 2.0 loader and serializer",
    source = {
        url = "https://codeload.github.com/syoyo/tinygltf/tar.gz/refs/tags/v2.9.5",
        strip = 1,
    },
    dependencies = {},
    headers = {
        { src = "tiny_gltf.h", dst = "include/tiny_gltf.h" },
        { src = "json.hpp", dst = "include/json.hpp" },
        { src = "stb_image.h", dst = "include/stb_image.h" },
        { src = "stb_image_write.h", dst = "include/stb_image_write.h" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
