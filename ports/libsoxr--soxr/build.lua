-- libsoxr 0.1.3 -- atomic core SoX Resampler library (without libsoxr-lsr wrapper).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libsoxr--soxr",
    version = "0.1.3",
    license = "LGPL-2.1",
    homepage = "https://sourceforge.net/projects/soxr/",
    description = "SoX Resampler core library (libsoxr) for high-quality 1D sample-rate conversion",
    source = {
        url = "https://downloads.sourceforge.net/project/soxr/soxr-0.1.3-Source.tar.xz",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = {
            WITH_LSR_BINDINGS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "soxr" },
        binaries = {},
    },
}
