-- sokol-args master -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "sokol--floooh/args",
    version = "master",
    license = "Zlib",
    homepage = "https://github.com/floooh/sokol",
    description = "Cross-platform CLI/URL argument parser header (atomic component of sokol)",
    source = {
        url = "https://codeload.github.com/floooh/sokol/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "sokol_args.h" } },
        include = "sokol_args.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
