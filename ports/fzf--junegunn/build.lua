-- fzf 0.60.3 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "fzf--junegunn",
    version = "0.60.3",
    license = "MIT",
    homepage = "https://github.com/junegunn/fzf",
    description = "General-purpose command-line fuzzy finder",
    source = {
        url = "https://codeload.github.com/junegunn/fzf/tar.gz/refs/tags/v0.60.3",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "fzf",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
