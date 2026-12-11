-- picohttpparser master -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "picohttpparser--h2o",
    version = "master",
    license = "MIT",
    homepage = "https://github.com/h2o/picohttpparser",
    description = "Tiny, primitive, fast HTTP/1.x request/response parser in C",
    source = {
        url = "https://codeload.github.com/h2o/picohttpparser/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "picohttpparser.h" }, { src = "picohttpparser.c" } },
        include = "picohttpparser.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
