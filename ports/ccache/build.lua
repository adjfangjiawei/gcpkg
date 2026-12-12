-- Pure build procedure for ccache (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}
