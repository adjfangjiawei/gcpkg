-- tl::expected 1.1.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "expected--tartanllama",
    version = "1.1.0",
    license = "CC0-1.0",
    homepage = "https://github.com/TartanLlama/expected",
    description = "C++11/14/17 std::expected implementation with functional-style extensions",
    source = {
        url = "https://codeload.github.com/TartanLlama/expected/tar.gz/refs/tags/v1.1.0",
        strip = 1,
    },
    dependencies = {},
    headers = { { src = "include/tl", dst = "include/tl" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
