-- Atomic `sys-ports/elfutils--sourceware/libelf` (Boundary #48 — direct cc, zero Autotools/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "elf",
    pc_name = "libelf",
    cmake_package = "libelf",
    cmake_target = "elfutils::elf",
    src_dirs = { "libelf" },
    install_headers = {
        { src = "libelf/libelf.h", dst = "libelf.h" },
        { src = "libelf/gelf.h", dst = "gelf.h" },
        { src = "libelf/nlist.h", dst = "nlist.h" },
        { src = "libelf/elf-knowledge.h", dst = "elfutils/elf-knowledge.h" },
    },
}
