-- glib-suite 2.90.1 -- umbrella composing atomic glib-core, gmodule, gobject, gio.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "glib-suite", version = "2.90.1", license = "LGPL-2.1-or-later",
    homepage = "https://docs.gtk.org/glib/",
    description = "Modular GLib umbrella composing atomic glib-core, gmodule, gobject, and gio",
    dependencies = { "glib-core", "gmodule", "gobject", "gio" },
}
