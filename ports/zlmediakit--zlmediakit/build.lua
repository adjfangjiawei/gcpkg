-- zlmediakit--zlmediakit 0.0.2026-51d62c1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            ENABLE_TESTS = "OFF",
            ENABLE_SERVER = "ON",
            ENABLE_WEBRTC = "OFF",
            ENABLE_MP4 = "OFF",
            ENABLE_HLS = "ON",
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "zlmediakit", "zltoolkit" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-ldl" },
    },
}
