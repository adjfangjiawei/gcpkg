-- Atomic `ports/glib--gnome/gobject` (Boundary #48 — links atomic core + libffi, zero Meson/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "gobject-2.0",
    pc_name = "gobject-2.0",
    cmake_package = "GLibGObject",
    cmake_target = "GLib::gobject",
    log_domain = "GLib-GObject",
    defines = { "GOBJECT_COMPILATION" },
    src_dirs = { "gobject" },
    install_headers = {
        { src = "gobject/glib-object.h", dst = "glib-object.h" },
        { src = "gobject", dst = "gobject" },
    },
}
