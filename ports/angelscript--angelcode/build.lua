-- angelscript 2.37.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "angelscript--angelcode",
    version = "2.37.0",
    license = "Zlib",
    homepage = "https://www.angelcode.com/angelscript/",
    description = "Cross-platform scripting library with C/C++-like syntax",
    source = {
        url = "https://www.angelcode.com/angelscript/sdk/files/angelscript_2.37.0.zip",
        strip = 1,
    },
    dependencies = {  },
    cmake = { source = "angelscript/projects/cmake", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "angelscript" },
        binaries = {},
    },
}
