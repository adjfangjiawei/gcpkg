-- dav1d 1.5.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    name = "dav1d--videolan",
    version = "1.5.1",
    license = "BSD-2-Clause",
    homepage = "https://code.videolan.org/videolan/dav1d",
    description = "Fast, cross-platform AV1 video decoder by VideoLAN",
    source = {
        url = "https://code.videolan.org/videolan/dav1d/-/archive/1.5.1/dav1d-1.5.1.tar.gz",
        strip = 1,
    },
    dependencies = {},
    meson = { options = {}, args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "dav1d" },
        binaries = { "@PREFIX@/bin" },
    },
}
