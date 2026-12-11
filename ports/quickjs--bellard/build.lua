-- quickjs 2025-04-26 -- zero-rebuild umbrella meta-port aggregating libquickjs + quickjs-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "quickjs--bellard",
    version = "2025-04-26",
    license = "MIT",
    homepage = "https://bellard.org/quickjs/",
    description = "Umbrella bundle for QuickJS ES2023 engine (libquickjs C library + qjs/qjsc CLI)",
    dependencies = { "quickjs--bellard/libquickjs" },
}
