-- LVGL 9.2.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "lvgl",
    version = "9.2.2",
    license = "MIT",
    homepage = "https://lvgl.io",
    description = "Light and Versatile Graphics Library for embedded GUIs",
    source = {
        url = "https://codeload.github.com/lvgl/lvgl/tar.gz/refs/tags/v9.2.2",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/lvgl" },
        libdirs = { "@LIBDIR@" },
        libs = { "lvgl" },
        binaries = {},
    },
}
