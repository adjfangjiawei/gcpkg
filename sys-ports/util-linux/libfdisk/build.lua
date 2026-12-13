-- Atomic `sys-ports/util-linux/libfdisk` (Boundary #48 — direct cc, links atomic libuuid + libblkid).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "fdisk",
    pc_name = "fdisk",
    cmake_package = "libfdisk",
    cmake_target = "util-linux::fdisk",
    sover = "1",
    sover_full = "1.1.0",
    src_dir = "libfdisk/src",
    helper_sources = {
        "lib/blkdev.c", "lib/canonicalize.c", "lib/crc32.c", "lib/env.c", "lib/fileutils.c",
        "lib/linux_version.c", "lib/mbsalign.c", "lib/md5.c", "lib/pager.c", "lib/path.c",
        "lib/randutils.c", "lib/strutils.c", "lib/sysfs.c",
    },
    header_subdir = "libfdisk",
    header_templates = { { src = "libfdisk/src/libfdisk.h.in", dst = "libfdisk/libfdisk.h" } },
    install_headers = { { src = "libfdisk/src/libfdisk.h", dst = "libfdisk/libfdisk.h" } },
}
