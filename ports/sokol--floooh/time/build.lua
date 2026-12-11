-- sokol-time master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "sokol--floooh/time",
    version = "master",
    license = "Zlib",
    homepage = "https://github.com/floooh/sokol",
    description = "High-resolution time measurement header (atomic component of sokol)",
    source = {
        url = "https://codeload.github.com/floooh/sokol/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "sokol_time.h" } },
        include = "sokol_time.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
