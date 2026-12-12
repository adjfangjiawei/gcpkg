-- patchelf 0.18.0 -- ELF dynamic linker and RPATH modification tool.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}
