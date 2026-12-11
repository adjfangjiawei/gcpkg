-- sokol-gfx master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "sokol--floooh/gfx",
    version = "master",
    license = "Zlib",
    homepage = "https://github.com/floooh/sokol",
    description = "Cross-platform 3D graphics API wrapper (atomic component of sokol)",
    source = {
        url = "https://codeload.github.com/floooh/sokol/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "sokol_gfx.h" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
