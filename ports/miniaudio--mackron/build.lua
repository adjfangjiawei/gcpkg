-- miniaudio 0.11.21 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    headers = { { src = "miniaudio.h", dst = "include/miniaudio.h" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
