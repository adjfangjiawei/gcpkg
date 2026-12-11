-- typescript 5.8.2 -- Node.js tool port managed by gcpkg's self-contained nodejs toolchain.
local recipe = require("gcpkg.recipe")

return recipe.npm {
    name = "typescript--microsoft",
    version = "5.8.2",
    license = "Apache-2.0",
    homepage = "https://www.typescriptlang.org",
    description = "TypeScript language compiler (tsc, tsserver)",
    source = {
        url = "https://registry.npmjs.org/typescript/-/typescript-5.8.2.tgz",
        strip = 1,
    },
    dependencies = { "nodejs" },
    npm = { args = {} },
    exports = {
        libdirs = { "@PREFIX@/lib/node_modules" },
        binaries = { "@PREFIX@/bin" },
    },
}
