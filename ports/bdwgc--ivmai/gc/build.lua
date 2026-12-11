-- bdwgc--ivmai/gc 8.2.12 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "bdwgc--ivmai/gc",
    version = "8.2.12",
    license = "MIT",
    homepage = "https://github.com/ivmai/bdwgc",
    description = "Boehm-Demers-Weiser conservative garbage collector (libgc)",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/ivmai/bdwgc/tar.gz/refs/tags/v8.2.12",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            build_tests = "OFF",
            enable_docs = "OFF",
            build_cord = "OFF",
            enable_threads = "ON",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "gc" },
        link_flags = { "-lpthread", "-ldl" },
    },
}
