-- caddy 2.9.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "caddy--caddyserver",
    version = "2.9.1",
    license = "Apache-2.0",
    homepage = "https://caddyserver.com",
    description = "Fast, extensible HTTPS web server and reverse proxy",
    source = {
        url = "https://codeload.github.com/caddyserver/caddy/tar.gz/refs/tags/v2.9.1",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/caddy" },
        output = "caddy",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
