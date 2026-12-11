-- backward-cpp 1.6 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "backward-cpp--bombela",
    version = "1.6",
    license = "MIT",
    homepage = "https://github.com/bombela/backward-cpp",
    description = "Beautiful stack trace pretty printer for C++",
    source = {
        url = "https://codeload.github.com/bombela/backward-cpp/tar.gz/refs/tags/v1.6",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "backward.hpp" } },
        include = "backward.hpp",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
