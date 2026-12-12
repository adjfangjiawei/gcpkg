-- libtorrent--arvidn 2.1.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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
