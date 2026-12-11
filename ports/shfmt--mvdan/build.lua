-- shfmt 3.11.0 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "shfmt--mvdan",
    version = "3.11.0",
    license = "BSD-3-Clause",
    homepage = "https://github.com/mvdan/sh",
    description = "Shell parser, formatter, and interpreter (POSIX/Bash/mksh)",
    source = {
        url = "https://codeload.github.com/mvdan/sh/tar.gz/refs/tags/v3.11.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/shfmt" },
        output = "shfmt",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
