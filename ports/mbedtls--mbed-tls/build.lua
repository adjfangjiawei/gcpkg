-- mbedtls 3.6.2 -- umbrella composing atomic mbedtls-suite components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "mbedtls--mbed-tls", version = "3.6.2", license = "Apache-2.0",
    homepage = "https://www.trustedfirmware.org/projects/mbed-tls/",
    description = "Modular MbedTLS umbrella composing atomic mbedcrypto, mbedx509, and mbedtls-tls",
    dependencies = { "mbedtls--mbed-tls/crypto", "mbedtls--mbed-tls/x509", "mbedtls--mbed-tls/tls" },
}
