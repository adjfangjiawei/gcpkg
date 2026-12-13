-- Atomic `sys-ports/ncurses--gnu/tinfo` (Boundary #48 — direct cc, zero Autotools/ln/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "tinfo",
    pc_name = "tinfo",
    cmake_package = "NcursesTinfo",
    cmake_target = "Ncurses::tinfo",
    src_dirs = { "ncurses/tinfo", "ncurses/tty" },
    install_headers = { "include/termcap.h", "include/unctrl.h" },
}
