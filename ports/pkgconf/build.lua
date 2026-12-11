-- pkgconf 2.3.0 -- umbrella meta-port composing atomic libpkgconf + pkgconf-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "pkgconf",
    version = "2.3.0",
    license = "ISC",
    homepage = "https://gitea.treehouse.systems/ariadne/pkgconf",
    description = "Self-contained package compiler and linker metadata toolkit (umbrella: libpkgconf + pkgconf-cli)",
    dependencies = { "pkgconf/libpkgconf", "pkgconf/cli" },
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
}
