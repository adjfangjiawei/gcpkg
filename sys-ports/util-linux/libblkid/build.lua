-- Atomic `sys-ports/util-linux/libblkid` (Boundary #48 — direct cc, links atomic libuuid).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "blkid",
    pc_name = "blkid",
    cmake_package = "libblkid",
    cmake_target = "util-linux::blkid",
    sover = "1",
    sover_full = "1.1.0",
    src_dir = "libblkid/src",
    helper_sources = {
        "lib/blkdev.c", "lib/canonicalize.c", "lib/crc32.c", "lib/crc32c.c", "lib/crc64.c",
        "lib/encode.c", "lib/env.c", "lib/idcache.c", "lib/linux_version.c", "lib/md5.c",
        "lib/path.c", "lib/randutils.c", "lib/sha1.c", "lib/strutils.c", "lib/sysfs.c", "lib/xxhash.c",
    },
    header_subdir = "blkid",
    header_templates = { { src = "libblkid/src/blkid.h.in", dst = "blkid/blkid.h" } },
    install_headers = { { src = "libblkid/src/blkid.h", dst = "blkid/blkid.h" } },
}
