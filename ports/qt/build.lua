-- qt 6.8.2 -- umbrella meta-port composing atomic Qt 6 Base + Add-on modules.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "qt",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Qt 6 modular umbrella composing atomic qt-core, qt-xml, qt-concurrent, qt-network, qt-sql, qt-gui, qt-widgets, and 17 official Qt 6 add-on ports",
    dependencies = { "qt/core" },
}
