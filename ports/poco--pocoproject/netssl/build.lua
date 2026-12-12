-- poco-netssl 1.14.1 -- atomic Poco C++ library component port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "PocoNetSSL", "PocoNet", "PocoCrypto", "PocoUtil", "PocoXML", "PocoJSON", "PocoFoundation" },
        binaries = {},
    },
}
