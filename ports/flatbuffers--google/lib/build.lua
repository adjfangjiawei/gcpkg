-- libflatbuffers 24.3.25 -- atomic FlatBuffers runtime/reflection library (no flatc compiler).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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
