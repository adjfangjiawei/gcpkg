-- bdwgc--ivmai/cord 8.2.12 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "bdwgc--ivmai/cord",
    version = "8.2.12",
    license = "MIT",
    homepage = "https://github.com/ivmai/bdwgc",
    description = "Boehm GC heavy-weight rope string library (libcord)",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/ivmai/bdwgc/tar.gz/refs/tags/v8.2.12",
        strip = 1,
    },
    dependencies = { "bdwgc--ivmai/gc" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            build_tests = "OFF",
            enable_docs = "OFF",
            build_cord = "ON",
            enable_threads = "ON",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cord", "gc" },
        link_flags = { "-lpthread", "-ldl" },
    },
}
