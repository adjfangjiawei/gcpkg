-- Atomic `ports/glib--gnome/core` (Boundary #48 — lightweight CMake, zero Meson/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "glib-2.0",
    pc_name = "glib-2.0",
    cmake_package = "GLibCore",
    cmake_target = "GLib::glib",
    log_domain = "GLib",
    defines = { "GLIB_COMPILATION" },
    src_dirs = { "glib" },
    install_glibconfig = true,
    install_headers = {
        { src = "glib/glib.h", dst = "glib.h" },
        { src = "glib/glib-unix.h", dst = "glib-unix.h" },
        { src = "glib", dst = "glib" },
    },
}
