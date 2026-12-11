-- ncurses 6.5 -- umbrella composing atomic ncurses-suite libraries.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "ncurses--gnu", version = "6.5", license = "MIT",
    homepage = "https://invisible-island.net/ncurses/",
    description = "Modular ncurses umbrella composing atomic tinfo, ncurses, panel, menu, and form libraries",
    dependencies = { "ncurses-tinfo--gnu", "ncurses-core--gnu", "ncurses-panel--gnu", "ncurses-menu--gnu", "ncurses-form--gnu" },
}
