-- z3 4.14.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "z3",
    version = "4.14.1",
    license = "MIT",
    homepage = "https://github.com/Z3Prover/z3",
    description = "Microsoft Z3 Theorem Prover and SMT Solver",
    source = {
        url = "https://codeload.github.com/Z3Prover/z3/tar.gz/refs/tags/z3-4.14.1",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "z3" },
        binaries = {},
    },
}
