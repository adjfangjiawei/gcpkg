-- openssl-suite 3.4.1 -- umbrella composing atomic openssl-crypto and openssl-ssl.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "openssl-suite", version = "3.4.1", license = "Apache-2.0",
    homepage = "https://www.openssl.org",
    description = "Modular OpenSSL umbrella composing atomic openssl-crypto and openssl-ssl",
    dependencies = { "openssl-crypto", "openssl-ssl" },
}
