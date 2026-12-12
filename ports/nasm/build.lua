-- nasm 2.16.03 -- tool port: exports bin/ so dependents get nasm on PATH.
-- Tool port: exports bin/ so dependents get nasm on PATH.
local recipe = require("gcpkg.recipe")
return recipe.autotools {
    autotools = { args = {} },
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
