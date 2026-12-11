-- buf 1.50.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "buf--bufbuild",
    version = "1.50.1",
    license = "Apache-2.0",
    homepage = "https://buf.build",
    description = "Modern Protocol Buffers build, lint, breaking-change detection, and codegen CLI",
    source = {
        url = "https://codeload.github.com/bufbuild/buf/tar.gz/refs/tags/v1.50.1",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/buf" },
        output = "buf",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
