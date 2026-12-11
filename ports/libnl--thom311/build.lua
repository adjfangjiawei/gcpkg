-- libnl 3.11.0 -- umbrella composing atomic libnl-suite libraries.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "libnl--thom311", version = "3.11.0", license = "LGPL-2.1-only",
    homepage = "https://github.com/thom311/libnl",
    description = "Modular libnl umbrella composing atomic libnl-core, libnl-genl, and libnl-route",
    dependencies = { "libnl--thom311/core", "libnl--thom311/genl", "libnl--thom311/route" },
}
