-- neo4j-cpp-driver--forhappy 0.0.2024-1d5d949 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "neo4j-cpp-driver--forhappy",
    version = "0.0.2024-1d5d949",
    license = "Apache-2.0",
    homepage = "https://github.com/forhappy/neo4j-cpp-driver",
    description = "C++ Bolt driver for the Neo4j graph database",

    source = {
        url = "https://codeload.github.com/forhappy/neo4j-cpp-driver/tar.gz/1d5d94961557",
        strip = 1,
    },
    dependencies = { "libneo4j-client--cleishm" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "neo4j-cpp-driver" },
    },
}
