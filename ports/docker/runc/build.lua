-- docker/runc 1.6.0 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "docker/runc",
    version = "1.6.0",
    license = "Apache-2.0",
    homepage = "https://github.com/opencontainers/runc",
    description = "runc OCI low-level container runtime CLI",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/opencontainers/runc/tar.gz/refs/tags/v1.6.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "runc",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
