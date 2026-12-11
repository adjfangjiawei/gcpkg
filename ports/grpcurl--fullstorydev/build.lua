-- grpcurl 1.9.3 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "grpcurl--fullstorydev",
    version = "1.9.3",
    license = "MIT",
    homepage = "https://github.com/fullstorydev/grpcurl",
    description = "Command-line tool for interacting with gRPC servers (like curl for gRPC)",
    source = {
        url = "https://codeload.github.com/fullstorydev/grpcurl/tar.gz/refs/tags/v1.9.3",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/grpcurl" },
        output = "grpcurl",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
