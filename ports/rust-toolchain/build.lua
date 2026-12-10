-- rust-toolchain -- thin umbrella alias to unified rust[standalone] (zero duplicate installs).
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "rust-toolchain",
    version = "1.75.0",
    license = "Apache-2.0 OR MIT",
    homepage = "https://www.rust-lang.org",
    description = "Alias umbrella to unified rust[standalone] (rustc-bin + cargo-bin)",
    dependencies = { "rust[standalone]" },
}
