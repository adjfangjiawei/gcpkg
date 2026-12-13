-- Atomic `sys-ports/util-linux/libsmartcols` (Boundary #48 — direct cc, zero Meson/Autotools/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "smartcols",
    pc_name = "smartcols",
    cmake_package = "libsmartcols",
    cmake_target = "util-linux::smartcols",
    sover = "1",
    sover_full = "1.1.0",
    src_dir = "libsmartcols/src",
    helper_sources = {
        "lib/color-names.c", "lib/env.c", "lib/fileutils.c", "lib/mbsalign.c",
        "lib/mbsedit.c", "lib/strutils.c", "lib/ttyutils.c",
    },
    header_subdir = "libsmartcols",
    header_templates = { { src = "libsmartcols/src/libsmartcols.h.in", dst = "libsmartcols/libsmartcols.h" } },
    install_headers = { { src = "libsmartcols/src/libsmartcols.h", dst = "libsmartcols/libsmartcols.h" } },
}
