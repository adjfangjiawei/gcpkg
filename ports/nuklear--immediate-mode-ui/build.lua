-- Nuklear 4.12.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
return recipe.header {
    headers = { { src = "nuklear.h", dst = "include/nuklear.h" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
