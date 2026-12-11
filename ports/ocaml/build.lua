-- ocaml 5.5.2 -- OCaml toolchain umbrella (compiler, dune, opam, build-rules).
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "ocaml",
    version = "5.5.2",
    license = "LGPL-2.1-only",
    homepage = "https://ocaml.org",
    description = "OCaml toolchain umbrella (compiler, Dune, opam, and dune build-rules)",
    dependencies = { "ocaml/compiler", "ocaml/dune", "ocaml/build-rules" },
}
