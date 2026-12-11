-- ankerl::nanobench 4.3.11 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "nanobench--martinus",
    version = "4.3.11",
    license = "MIT",
    homepage = "https://nanobench.ankerl.com",
    description = "Simple, fast, accurate single-header microbenchmarking functionality for C++11/14/17/20",
    source = {
        url = "https://codeload.github.com/martinus/nanobench/tar.gz/refs/tags/v4.3.11",
        strip = 1,
    },
    dependencies = {},
    headers = { { src = "src/include/nanobench.h", dst = "include/nanobench.h" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
