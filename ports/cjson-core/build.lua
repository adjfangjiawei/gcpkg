-- cjson-core 1.7.18 -- atomic cJSON core C library (without cJSON_Utils).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "cjson-core",
    version = "1.7.18",
    license = "MIT",
    homepage = "https://github.com/DaveGamble/cJSON",
    description = "Atomic cJSON ultralightweight C JSON parser/printer library (core only)",
    source = {
        url = "https://codeload.github.com/DaveGamble/cJSON/tar.gz/refs/tags/v1.7.18",
        strip = 1,
    },
    dependencies = {},
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/cjson" },
        libdirs = { "@LIBDIR@" },
        libs = { "cjson" },
        binaries = {},
    },
}
