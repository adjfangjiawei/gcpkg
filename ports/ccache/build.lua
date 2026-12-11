-- ccache 4.10.2 -- fast C/C++ compiler cache built from source.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "ccache",
    version = "4.10.2",
    license = "GPL-3.0-or-later",
    homepage = "https://ccache.dev",
    description = "Fast C/C++ compiler cache tool port",
    source = {
        url = "https://github.com/ccache/ccache/releases/download/v4.10.2/ccache-4.10.2.tar.xz",
        strip = 1,
    },
    dependencies = { "zstd--facebook", "xxhash--cyan4973", "fmt--fmtlib" },
    cmake = { defines = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}
