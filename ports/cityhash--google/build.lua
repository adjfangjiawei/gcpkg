-- cityhash master -- family of fast non-cryptographic hash functions for strings by Google.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "cityhash--google",
    version = "master",
    license = "MIT",
    homepage = "https://github.com/google/cityhash",
    description = "Family of fast non-cryptographic hash functions for strings",
    source = {
        url = "https://codeload.github.com/google/cityhash/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {},
    autotools = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cityhash" },
    },
}
