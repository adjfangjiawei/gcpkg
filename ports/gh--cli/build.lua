-- gh 2.67.0 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "gh--cli",
    version = "2.67.0",
    license = "MIT",
    homepage = "https://cli.github.com",
    description = "Official GitHub command-line tool",
    source = {
        url = "https://codeload.github.com/cli/cli/tar.gz/refs/tags/v2.67.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/gh" },
        output = "gh",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
