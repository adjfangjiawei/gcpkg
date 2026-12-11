-- sokol-app master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "sokol--floooh/app",
    version = "master",
    license = "Zlib",
    homepage = "https://github.com/floooh/sokol",
    description = "Cross-platform window/input/context lifecycle header (atomic component of sokol)",
    source = {
        url = "https://codeload.github.com/floooh/sokol/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "sokol_app.h" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
