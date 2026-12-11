-- libtorrent--arvidn 2.1.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libtorrent--arvidn",
    version = "2.1.3",
    license = "BSD-3-Clause",
    homepage = "https://libtorrent.org",
    description = "Efficient feature-complete C++ BitTorrent implementation (libtorrent-rasterbar)",

    source = {
        url = "https://codeload.github.com/arvidn/libtorrent/tar.gz/refs/tags/v2.1.3",
        strip = 1,
    },
    dependencies = { "boost--boostorg", "openssl" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            build_tests = "OFF",
            build_examples = "OFF",
            build_tools = "OFF",
            ["python-bindings"] = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "torrent-rasterbar" },
        link_flags = { "-lpthread" },
    },
}
