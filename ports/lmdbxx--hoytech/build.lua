-- lmdb++ 1.0.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    headers = { { src = "lmdb++.h", dst = "include/lmdb++.h" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
