-- esbuild 0.25.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "esbuild--evanw",
    version = "0.25.1",
    license = "MIT",
    homepage = "https://esbuild.github.io",
    description = "Extremely fast JavaScript and TypeScript bundler and minifier",
    source = {
        url = "https://codeload.github.com/evanw/esbuild/tar.gz/refs/tags/v0.25.1",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/esbuild" },
        output = "esbuild",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
