-- ankerl::nanobench 4.3.11 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    headers = { { src = "src/include/nanobench.h", dst = "include/nanobench.h" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
