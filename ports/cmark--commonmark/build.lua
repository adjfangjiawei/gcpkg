-- cmark 0.31.1 -- zero-rebuild umbrella meta port composing libcmark + optional cmark-cli.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "cmark--commonmark",
    version = "0.31.1",
    license = "BSD-2-Clause",
    homepage = "https://github.com/commonmark/cmark",
    description = "Umbrella meta port composing atomic libcmark library + optional cmark-cli (zero rebuild)",
    dependencies = { "cmark--commonmark/lib" },
}
