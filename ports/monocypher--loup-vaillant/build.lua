-- monocypher 4.0.2 -- easy-to-use, small, auditable C crypto library.
local recipe = require("gcpkg.recipe")

return recipe.make {
    name = "monocypher--loup-vaillant",
    version = "4.0.2",
    license = "BSD-2-Clause OR CC0-1.0",
    homepage = "https://monocypher.org",
    description = "Small, easy-to-use, auditable cryptographic library in C (ChaCha20, Poly1305, BLAKE2b, X25519, Ed25519)",
    source = {
        url = "https://monocypher.org/download/monocypher-4.0.2.tar.gz",
        strip = 1,
    },
    dependencies = {},
    make = {
        vars = function(ctx)
            return { PREFIX = ctx.prefix }
        end,
        targets = { "library" },
        install_target = "install",
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "monocypher" },
        binaries = {},
    },
}
