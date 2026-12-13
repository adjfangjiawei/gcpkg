-- Atomic `sys-ports/ncurses--gnu/menu` (Boundary #48 — direct cc, links atomic core).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "menu",
    pc_name = "menu",
    cmake_package = "NcursesMenu",
    cmake_target = "Ncurses::menu",
    src_dirs = { "menu" },
    install_headers = { "menu/menu.h", "menu/eti.h" },
}
