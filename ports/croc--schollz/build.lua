-- croc 10.2.2 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "croc--schollz",
    version = "10.2.2",
    license = "MIT",
    homepage = "https://github.com/schollz/croc",
    description = "Easily and securely send files and folders between any two computers",
    source = {
        url = "https://codeload.github.com/schollz/croc/tar.gz/refs/tags/v10.2.2",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "croc",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}
