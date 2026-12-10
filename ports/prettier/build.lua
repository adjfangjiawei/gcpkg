-- prettier 3.5.3 -- Node.js tool port managed by gcpkg's self-contained nodejs toolchain.
local recipe = require("gcpkg.recipe")

return recipe.npm {
    name = "prettier",
    version = "3.5.3",
    license = "MIT",
    homepage = "https://prettier.io",
    description = "Opinionated code formatter for JS/TS/CSS/HTML/JSON/YAML/Markdown",
    source = {
        url = "https://registry.npmjs.org/prettier/-/prettier-3.5.3.tgz",
        strip = 1,
    },
    dependencies = { "nodejs" },
    npm = { args = {} },
    exports = {
        libdirs = { "@PREFIX@/lib/node_modules" },
        binaries = { "@PREFIX@/bin" },
    },
}
