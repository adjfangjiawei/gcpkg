-- lcms2 2.16 -- umbrella meta-port composing atomic liblcms2 + lcms2-tools.

local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "lcms2--mm2",
    version = "2.16",
    license = "MIT",
    homepage = "https://www.littlecms.com",
    description = "Little CMS color management engine (meta-port: liblcms2 + lcms2-tools)",
    dependencies = { "liblcms2--mm2", "lcms2-tools--mm2" },
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
