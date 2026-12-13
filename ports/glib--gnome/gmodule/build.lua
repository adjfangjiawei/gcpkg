-- Atomic `ports/glib--gnome/gmodule` (Boundary #48 — links atomic core, zero Meson/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "gmodule-2.0",
    pc_name = "gmodule-2.0",
    cmake_package = "GLibGModule",
    cmake_target = "GLib::gmodule",
    log_domain = "GModule",
    defines = { "GMODULE_COMPILATION" },
    src_dirs = { "gmodule" },
    install_headers = {
        { src = "gmodule/gmodule.h", dst = "gmodule.h" },
        { src = "gmodule/gmodule-visibility.h", dst = "gmodule/gmodule-visibility.h" },
    },
}
