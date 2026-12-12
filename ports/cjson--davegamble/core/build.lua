-- cjson-core 1.7.18 -- atomic cJSON core C library (without cJSON_Utils).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/cjson" },
        libdirs = { "@LIBDIR@" },
        libs = { "cjson" },
        binaries = {},
    },
}
