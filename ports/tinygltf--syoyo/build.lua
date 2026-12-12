-- tinygltf 2.9.5 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    headers = {
        { src = "tiny_gltf.h", dst = "include/tiny_gltf.h" },
        { src = "json.hpp", dst = "include/json.hpp" },
        { src = "stb_image.h", dst = "include/stb_image.h" },
        { src = "stb_image_write.h", dst = "include/stb_image_write.h" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
