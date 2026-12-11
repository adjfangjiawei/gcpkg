-- hugo 0.145.0 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "hugo--gohugoio",
    version = "0.145.0",
    license = "Apache-2.0",
    homepage = "https://gohugo.io",
    description = "Fast and flexible static site generator",
    source = {
        url = "https://codeload.github.com/gohugoio/hugo/tar.gz/refs/tags/v0.145.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "hugo",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
