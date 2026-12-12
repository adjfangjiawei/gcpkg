-- Pure build procedure for sokol--floooh/audio (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "sokol_audio.h", dst = "sokol_audio.h" } },
        include = "sokol_audio.h",
        cxx = false,
        cmake_package = "sokol_audio",
        cmake_target = "sokol::audio",
        pc_name = "sokol-audio",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}
