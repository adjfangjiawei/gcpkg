-- py-cython 3.0.12 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-cython--cython",
    version = "3.0.12",
    license = "Apache-2.0",
    homepage = "https://cython.org",
    description = "Optimizing static compiler for Python and C/C++ extensions",
    source = {
        url = "https://codeload.github.com/cython/cython/tar.gz/refs/tags/3.0.12",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = {
        binaries = { "@PREFIX@/bin" },
    },
}
