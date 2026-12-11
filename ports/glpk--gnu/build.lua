-- glpk 5.0 -- GNU Linear Programming Kit (pure C, Clang static).
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "glpk--gnu",
    version = "5.0",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/glpk/",
    description = "GNU Linear Programming Kit (LP/MIP solver library and glpsol CLI)",
    abi_surface = "c",
    source = {
        url = "https://ftp.gnu.org/gnu/glpk/glpk-5.0.tar.gz",
        strip = 1,
    },
    dependencies = { "gmp--gmplib" },
    autotools = {
        configure_args = { "--disable-dependency-tracking", "--with-gmp" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "glpk" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lm" },
    },
}
