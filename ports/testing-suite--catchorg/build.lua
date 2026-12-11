-- testing-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "testing-suite--catchorg",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://github.com/catchorg/Catch2",
    description = "Modular umbrella bundle for C/C++ unit testing, mocking, and microbenchmarking",
    dependencies = {  },
}
