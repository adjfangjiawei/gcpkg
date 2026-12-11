-- crypto-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "crypto-suite--openssl",
    version = "1.0.0",
    license = "Apache-2.0",
    homepage = "https://www.openssl.org",
    description = "Modular umbrella bundle for C/C++ cryptography libraries (openssl, mbedtls, libsodium, blake3, monocypher, argon2, liboqs)",
    dependencies = {  },
}
