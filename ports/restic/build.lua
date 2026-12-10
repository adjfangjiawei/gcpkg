-- restic 0.17.3 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "restic",
    version = "0.17.3",
    license = "BSD-2-Clause",
    homepage = "https://restic.net",
    description = "Fast, secure, efficient backup program",
    source = {
        url = "https://codeload.github.com/restic/restic/tar.gz/refs/tags/v0.17.3",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/restic" },
        output = "restic",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
