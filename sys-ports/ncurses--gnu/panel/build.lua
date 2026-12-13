-- Atomic `sys-ports/ncurses--gnu/panel` (Boundary #48 — direct cc, links atomic core).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "panel",
    pc_name = "panel",
    cmake_package = "NcursesPanel",
    cmake_target = "Ncurses::panel",
    src_dirs = { "panel" },
    install_headers = { "panel/panel.h" },
}
