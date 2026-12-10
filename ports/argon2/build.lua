-- argon2 20190702 -- Password hashing C library (PHC winner).
local recipe = require("gcpkg.recipe")

return recipe.make {
    name = "argon2",
    version = "20190702",
    license = "CC0-1.0 OR Apache-2.0",
    homepage = "https://github.com/P-H-C/phc-winner-argon2",
    description = "Reference C implementation of Argon2 password-hashing function",
    source = {
        url = "https://codeload.github.com/P-H-C/phc-winner-argon2/tar.gz/refs/tags/20190702",
        strip = 1,
    },
    dependencies = {},
    make = {
        vars = function(ctx) return { PREFIX = ctx.prefix, LIBRARY_REL = "lib" } end,
        targets = { "all" },
        install_target = "install",
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "argon2" },
        binaries = { "@PREFIX@/bin" },
    },
}
