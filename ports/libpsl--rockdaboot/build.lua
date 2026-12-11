-- libpsl 0.21.5 -- Public Suffix List C library (official release tarball with PSL data; Meson build).
local recipe = require("gcpkg.recipe")

return recipe.meson {
    name = "libpsl--rockdaboot",
    version = "0.21.5",
    description = "Public Suffix List C library",
    license = "MIT",
    homepage = "https://github.com/rockdaboot/libpsl",
    source = {
        url = "https://github.com/rockdaboot/libpsl/releases/download/0.21.5/libpsl-0.21.5.tar.gz",
        strip = 1,
    },
    dependencies = {},
    meson = {
        options = {},
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "psl" },
        binaries = {},
    },
}
