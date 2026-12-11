-- lisp 2.6.11 -- Common Lisp & Scheme umbrella (SBCL, ECL, ASDF build-rules).
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "lisp",
    version = "2.6.11",
    license = "BSD-2-Clause",
    homepage = "https://common-lisp.net",
    description = "Common Lisp toolchain umbrella (SBCL, ECL, and ASDF build-rules)",
    dependencies = { "lisp/sbcl", "lisp/build-rules" },
}
