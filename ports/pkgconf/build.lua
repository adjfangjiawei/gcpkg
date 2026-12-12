-- Pure build procedure for pkgconf umbrella (all static metadata & members in features.yaml).
local recipe = require("gcpkg.recipe")
return recipe.meta {
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
}
