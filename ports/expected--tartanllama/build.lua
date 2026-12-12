-- tl::expected 1.1.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    headers = { { src = "include/tl", dst = "include/tl" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
