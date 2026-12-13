-- Atomic `sys-ports/ncurses--gnu/core` (Boundary #48 — direct cc, links atomic tinfo).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "ncurses",
    pc_name = "ncurses",
    cmake_package = "NcursesCore",
    cmake_target = "Ncurses::ncurses",
    src_dirs = { "ncurses/base", "ncurses/widechar" },
    install_headers = { "include/curses.h" },
}
