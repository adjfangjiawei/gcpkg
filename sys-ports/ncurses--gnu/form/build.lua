-- Atomic `sys-ports/ncurses--gnu/form` (Boundary #48 — direct cc, links atomic core).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "form",
    pc_name = "form",
    cmake_package = "NcursesForm",
    cmake_target = "Ncurses::form",
    src_dirs = { "form" },
    install_headers = { "form/form.h" },
}
