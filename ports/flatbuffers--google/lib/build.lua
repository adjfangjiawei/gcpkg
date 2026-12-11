-- libflatbuffers 24.3.25 -- atomic FlatBuffers runtime/reflection library (no flatc compiler).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "flatbuffers--google/lib",
    version = "24.3.25",
    license = "Apache-2.0",
    homepage = "https://github.com/google/flatbuffers",
    description = "Atomic FlatBuffers C++ runtime, JSON parser, and reflection library",
    source = {
        url = "https://codeload.github.com/google/flatbuffers/tar.gz/refs/tags/v24.3.25",
        sha256 = "4157c5cacdb59737c5d627e47ac26b140e9ee28b1102f812b36068aab728c1ed",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = {
            FLATBUFFERS_BUILD_FLATC = "OFF",
            FLATBUFFERS_BUILD_TESTS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "flatbuffers" },
        binaries = {},
    },
}
