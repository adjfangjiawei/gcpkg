-- boringssl-suite 0.20250114.0 -- umbrella composing atomic BoringSSL libraries.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "boringssl--google/suite", version = "0.20250114.0", license = "ISC",
    homepage = "https://boringssl.googlesource.com/boringssl",
    description = "Modular Chromium BoringSSL umbrella composing atomic crypto, ssl, pki, and decrepit",
    dependencies = { "boringssl--google/crypto", "boringssl--google/ssl" },
}
