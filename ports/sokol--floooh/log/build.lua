-- sokol-log master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "sokol--floooh/log",
    version = "master",
    license = "Zlib",
    homepage = "https://github.com/floooh/sokol",
    description = "Minimal structured logging header (atomic component of sokol)",
    source = {
        url = "https://codeload.github.com/floooh/sokol/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "sokol_log.h" } },
        include = "sokol_log.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
