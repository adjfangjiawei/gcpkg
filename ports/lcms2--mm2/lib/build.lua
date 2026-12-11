-- liblcms2 2.16 -- atomic Little CMS color management C library port.

local recipe = require("gcpkg.recipe")

return recipe.meson {
    name = "lcms2--mm2/lib",
    version = "2.16",
    license = "MIT",
    homepage = "https://www.littlecms.com",
    description = "Little CMS color management C library (atomic core)",
    source = {
        url = "https://github.com/mm2/Little-CMS/releases/download/lcms2.16/lcms2-2.16.tar.gz",
        sha256 = "d873d34ad8b9b4cea010631f1a6228d2087475e4dc5e763eb81acc23d9d45a51",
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
        libs = { "lcms2", "m", "pthread" },
        binaries = {},
    },
}
