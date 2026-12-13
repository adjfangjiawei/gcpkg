-- Atomic `ports/glib--gnome/gio` (Boundary #48 — links atomic core + gmodule + gobject, zero Meson/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "gio-2.0",
    pc_name = "gio-2.0",
    cmake_package = "GLibGIO",
    cmake_target = "GLib::gio",
    log_domain = "GLib-GIO",
    defines = { "GIO_COMPILATION" },
    src_dirs = { "gio" },
    install_headers = { { src = "gio", dst = "gio" } },
}
