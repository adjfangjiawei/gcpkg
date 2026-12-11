-- age 1.2.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "age--filosottile",
    version = "1.2.1",
    license = "BSD-3-Clause",
    homepage = "https://age-encryption.org",
    description = "Simple, modern, and secure file encryption tool and library",
    source = {
        url = "https://codeload.github.com/FiloSottile/age/tar.gz/refs/tags/v1.2.1",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/age", "./cmd/age-keygen" },
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
