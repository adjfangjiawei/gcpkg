-- Atomic `sys-ports/elfutils--sourceware/libdw` (Boundary #48 — direct cc, links atomic libelf).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "dw",
    pc_name = "libdw",
    cmake_package = "libdw",
    cmake_target = "elfutils::dw",
    src_dirs = { "libdw", "libdwelf", "libdwfl", "libebl" },
    install_headers = {
        { src = "libdw/libdw.h", dst = "elfutils/libdw.h" },
        { src = "libdw/dwarf.h", dst = "dwarf.h" },
        { src = "libdwelf/libdwelf.h", dst = "elfutils/libdwelf.h" },
        { src = "libdwfl/libdwfl.h", dst = "elfutils/libdwfl.h" },
    },
}
