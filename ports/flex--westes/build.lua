-- flex 2.6.4 -- self-contained build/codegen tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "flex--westes",
    version = "2.6.4",
    license = "BSD-2-Clause",
    homepage = "https://github.com/westes/flex",
    description = "Fast lexical analyzer generator (lex-compatible)",
    source = {
        url = "https://github.com/westes/flex/releases/download/v2.6.4/flex-2.6.4.tar.gz",
        strip = 1,
    },
    dependencies = { "m4--gnu" },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}
