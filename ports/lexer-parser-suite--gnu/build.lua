-- lexer-parser-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "lexer-parser-suite--gnu",
    version = "1.0.0",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/bison/",
    description = "Self-contained parser and lexer generator suite (m4, flex, bison, re2c, gperf)",
    dependencies = {  },
}
