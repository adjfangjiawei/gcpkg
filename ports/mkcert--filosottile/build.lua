-- mkcert 1.4.4 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "mkcert--filosottile",
    version = "1.4.4",
    license = "BSD-3-Clause",
    homepage = "https://github.com/FiloSottile/mkcert",
    description = "Zero-config tool to make locally trusted development TLS certificates",
    source = {
        url = "https://codeload.github.com/FiloSottile/mkcert/tar.gz/refs/tags/v1.4.4",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "mkcert",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
