-- yq 4.45.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "yq--mikefarah",
    version = "4.45.1",
    license = "MIT",
    homepage = "https://mikefarah.gitbook.io/yq/",
    description = "Portable command-line YAML, JSON, XML, CSV, and TOML processor",
    source = {
        url = "https://codeload.github.com/mikefarah/yq/tar.gz/refs/tags/v4.45.1",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "yq",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
