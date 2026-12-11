-- conduktor--conduktor 0.10.0 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "conduktor--conduktor",
    version = "0.10.0",
    license = "Apache-2.0",
    homepage = "https://www.conduktor.io",
    description = "Conduktor Kafka management CLI (conduktor ctl)",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/conduktor/ctl/tar.gz/refs/tags/v0.10.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "conduktor",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
