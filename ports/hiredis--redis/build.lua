-- hiredis 1.2.0 -- gcpkg port definition.
-- Redis C client; tests/SSL disabled.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "hiredis--redis",
    version = "1.2.0",
    license = "BSD-3-Clause",
    homepage = "https://github.com/redis/hiredis",
    description = "Minimalistic C client for Redis",
    source = {
        url = "https://codeload.github.com/redis/hiredis/tar.gz/refs/tags/v1.2.0",
        sha256 = "82ad632d31ee05da13b537c124f819eb88e18851d9cb0c30ae0552084811588c",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "hiredis",
      },
      binaries = {},
    },
}
