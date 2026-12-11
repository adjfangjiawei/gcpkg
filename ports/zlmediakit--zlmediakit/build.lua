-- zlmediakit--zlmediakit 0.0.2026-51d62c1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "zlmediakit--zlmediakit",
    version = "0.0.2026-51d62c1",
    license = "MIT",
    homepage = "https://github.com/ZLMediaKit/ZLMediaKit",
    description = "High-performance C++11 RTSP/RTMP/HLS/HTTP-FLV/WebRTC media streaming framework",

    source = {
        url = "https://codeload.github.com/ZLMediaKit/ZLMediaKit/tar.gz/51d62c1a34fa",
        strip = 1,
    },
    dependencies = { "openssl", "zlib--madler" },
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
