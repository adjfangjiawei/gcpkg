-- docker/cli 29.10.2 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "docker/cli",
    version = "29.10.2",
    license = "Apache-2.0",
    homepage = "https://github.com/docker/cli",
    description = "Official Docker command-line interface (docker)",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/docker/cli/tar.gz/refs/tags/v29.10.2",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/docker" },
        output = "docker",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
