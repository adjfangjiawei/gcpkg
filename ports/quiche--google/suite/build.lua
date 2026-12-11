-- quiche-suite -- umbrella meta-port composing all atomic quiche components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "quiche--google/suite", version = "main", license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Modular Chromium QUICHE umbrella composing atomic common, http2, spdy, balsa, quic, and ohttp",
    dependencies = { "quiche--google/common" },
}
