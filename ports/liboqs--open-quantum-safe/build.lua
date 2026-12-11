-- liboqs 0.12.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "liboqs--open-quantum-safe", version = "0.12.0", license = "MIT",
    homepage = "https://openquantumsafe.org",
    description = "Open Quantum Safe C library for post-quantum cryptographic algorithms (ML-KEM, ML-DSA)",
    source = { url = "https://codeload.github.com/open-quantum-safe/liboqs/tar.gz/refs/tags/0.12.0", strip = 1 },
    dependencies = { "openssl" }, cmake = { defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "oqs" }, binaries = {} },
}
