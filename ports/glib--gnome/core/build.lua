-- glib-core 2.90.1 -- atomic GLib libglib-2.0 component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.meson {
    name = "glib--gnome/core", version = "2.90.1", license = "LGPL-2.1-or-later",
    homepage = "https://docs.gtk.org/glib/",
    description = "GLib atomic core data structures, main loop, and threading library (libglib-2.0)",
    source = { url = "https://download.gnome.org/sources/glib/2.90/glib-2.90.1.tar.xz", strip = 1 },
    dependencies = { "meson--mesonbuild", "libffi", "pcre2--pcre2project", "zlib--madler" },
    meson = { args = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "gobject-2.0", "gmodule-2.0", "gio-2.0", "gthread-2.0" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other:gsub("%-", "%%-"):gsub("%.", "%%.") .. "[%.]") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/glib-2.0", "@LIBDIR@/glib-2.0/include" }, libdirs = { "@LIBDIR@" }, libs = { "glib-2.0" }, binaries = {} },
}
