-- qt-base 6.8.2 -- umbrella meta-port composing atomic Qt 6 Base modules.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "qt/base",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Qt 6 Base umbrella composing atomic qt-core, qt-xml, qt-concurrent, qt-network, qt-sql, qt-test, qt-gui, qt-widgets, qt-opengl, qt-printsupport",
    dependencies = { "qt/core" },
}
