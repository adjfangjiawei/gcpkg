-- Atomic `sys-ports/util-linux/libuuid` (Boundary #48 — direct cc, zero Meson/Autotools/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "uuid",
    pc_name = "uuid",
    cmake_package = "libuuid",
    cmake_target = "util-linux::uuid",
    sover = "1",
    sover_full = "1.3.0",
    src_dir = "libuuid/src",
    helper_sources = { "lib/randutils.c", "lib/md5.c", "lib/sha1.c" },
    header_subdir = "uuid",
    install_headers = { { src = "libuuid/src/uuid.h", dst = "uuid/uuid.h" } },
}
