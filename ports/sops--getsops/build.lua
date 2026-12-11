-- sops 3.9.4 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "sops--getsops",
    version = "3.9.4",
    license = "MPL-2.0",
    homepage = "https://getsops.io",
    description = "Simple and flexible tool for managing encrypted secrets in YAML/JSON/ENV/INI",
    source = {
        url = "https://codeload.github.com/getsops/sops/tar.gz/refs/tags/v3.9.4",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/sops" },
        output = "sops",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
