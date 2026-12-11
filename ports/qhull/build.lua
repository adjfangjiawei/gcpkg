-- qhull 2020.2 -- zero-rebuild umbrella meta-port aggregating libqhull + libqhull-cpp + qhull-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "qhull",
    version = "2020.2",
    license = "Qhull",
    homepage = "http://www.qhull.org",
    description = "Umbrella bundle for Qhull (libqhull C library, libqhull-cpp C++ wrapper, qhull-cli tools)",
    dependencies = { "libqhull--qhull" },
}
