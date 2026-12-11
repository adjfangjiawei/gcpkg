-- wyhash master -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "wyhash--wangyi-fudan",
    version = "master",
    license = "Unlicense",
    homepage = "https://github.com/wangyi-fudan/wyhash",
    description = "Extremely fast portable non-cryptographic hash function and PRNG in C/C++",
    source = {
        url = "https://codeload.github.com/wangyi-fudan/wyhash/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "wyhash.h" } },
        include = "wyhash.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
