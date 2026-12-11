-- Nuklear 4.12.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
return recipe.header {
    name = "nuklear--immediate-mode-ui", version = "4.12.3", license = "MIT OR Public-Domain",
    homepage = "https://github.com/Immediate-Mode-UI/Nuklear",
    description = "Single-header ANSI C immediate-mode cross-platform GUI library",
    source = { url = "https://codeload.github.com/Immediate-Mode-UI/Nuklear/tar.gz/refs/tags/4.12.3", strip = 1 },
    dependencies = {},
    headers = { { src = "nuklear.h", dst = "include/nuklear.h" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
