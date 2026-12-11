-- docker/buildx 0.39.1 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "docker/buildx",
    version = "0.39.1",
    license = "Apache-2.0",
    homepage = "https://github.com/docker/buildx",
    description = "Docker Buildx CLI plugin for BuildKit extended builds",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/docker/buildx/tar.gz/refs/tags/v0.39.1",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/buildx" },
        output = "docker-buildx",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
