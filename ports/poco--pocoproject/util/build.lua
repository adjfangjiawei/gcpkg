-- poco-util 1.14.1 -- atomic Poco C++ library component port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "PocoUtil", "PocoXML", "PocoJSON", "PocoFoundation" },
        binaries = {},
    },
}
