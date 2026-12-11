-- rust-dev-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/rust-dev",
    version = "1.0.0",
    license = "Apache-2.0 OR MIT",
    homepage = "https://www.rust-lang.org",
    description = "Self-contained Rust development suite (rust-toolchain + optional CLI tools)",
    dependencies = { "rust--rust-lang[standalone]" },
}
