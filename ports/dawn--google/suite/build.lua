-- dawn-suite -- umbrella meta-port composing all atomic dawn components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "dawn--google/suite", version = "main", license = "BSD-3-Clause",
    homepage = "https://dawn.googlesource.com/dawn",
    description = "Modular Chromium Dawn WebGPU umbrella composing atomic common, tint, wire, proc, and native",
    dependencies = { "dawn--google/common" },
}
