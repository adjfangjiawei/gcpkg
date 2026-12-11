-- ocaml/compiler 5.5.2 -- Official OCaml native & bytecode compiler built from source.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "ocaml/compiler",
    version = "5.5.2",
    license = "LGPL-2.1-only WITH OCaml-LGPL-linking-exception",
    homepage = "https://ocaml.org",
    description = "OCaml functional/imperative/OO language compiler and runtime",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/ocaml/ocaml/tar.gz/refs/tags/5.5.2",
        strip = 1,
    },
    dependencies = { "zstd--facebook" },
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
