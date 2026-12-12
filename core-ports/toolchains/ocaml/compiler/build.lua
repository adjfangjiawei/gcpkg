-- ocaml/compiler 5.5.2 -- Official OCaml native & bytecode compiler built from source.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        configure_args = { "--disable-ocamldoc" },
        targets = { "world.opt" },
    },
    exports = {
        includes = { "@PREFIX@/lib/ocaml" },
        libdirs = { "@PREFIX@/lib/ocaml" },
        binaries = { "@PREFIX@/bin" },
    },
}
