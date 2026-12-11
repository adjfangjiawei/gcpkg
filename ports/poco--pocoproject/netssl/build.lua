-- poco-netssl 1.14.1 -- atomic Poco C++ library component port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "poco--pocoproject/netssl",
    version = "1.14.1",
    license = "BSL-1.0",
    homepage = "https://pocoproject.org",
    description = "Poco NetSSL HTTPS/TLS networking component (atomic)",
    source = {
        url = "https://codeload.github.com/pocoproject/poco/tar.gz/refs/tags/poco-1.14.1-release",
        strip = 1,
    },
    dependencies = { "openssl", "expat--libexpat" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "PocoNetSSL", "PocoNet", "PocoCrypto", "PocoUtil", "PocoXML", "PocoJSON", "PocoFoundation" },
        binaries = {},
    },
}
