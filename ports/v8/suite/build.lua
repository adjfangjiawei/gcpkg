-- v8-suite -- umbrella meta-port composing all atomic v8 components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "v8/suite", version = "13.2.152.36", license = "BSD-3-Clause",
    homepage = "https://v8.dev",
    description = "Modular V8 JavaScript/WebAssembly engine umbrella composing 8 atomic V8 components",
    dependencies = { "v8/libbase" },
}
