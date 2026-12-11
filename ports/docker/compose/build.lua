-- docker/compose 5.8.1 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "docker/compose",
    version = "5.8.1",
    license = "Apache-2.0",
    homepage = "https://github.com/docker/compose",
    description = "Docker Compose multi-container orchestration CLI plugin",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/docker/compose/tar.gz/refs/tags/v5.8.1",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd" },
        output = "docker-compose",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
