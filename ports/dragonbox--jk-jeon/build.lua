-- dragonbox 1.1.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "dragonbox--jk-jeon",
    version = "1.1.3",
    license = "Apache-2.0 OR BSL-1.0",
    homepage = "https://github.com/jk-jeon/dragonbox",
    description = "Reference implementation of Dragonbox float-to-string conversion algorithm",
    source = {
        url = "https://codeload.github.com/jk-jeon/dragonbox/tar.gz/refs/tags/1.1.3",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/dragonbox-1.1.3" },
        libdirs = { "@LIBDIR@" },
        libs = { "dragonbox_to_chars" },
        binaries = {},
    },
}
