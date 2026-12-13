-- Atomic `sys-ports/util-linux/libmount` (Boundary #48 — direct cc, links atomic libblkid).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "mount",
    pc_name = "mount",
    cmake_package = "libmount",
    cmake_target = "util-linux::mount",
    sover = "1",
    sover_full = "1.1.0",
    src_dir = "libmount/src",
    exclude_sources = { "context_veritydev.c", "hook_selinux.c" },
    helper_sources = {
        "lib/blkdev.c", "lib/canonicalize.c", "lib/env.c", "lib/fileutils.c", "lib/linux_version.c",
        "lib/loopdev.c", "lib/mangle.c", "lib/match.c", "lib/monotonic.c", "lib/path.c",
        "lib/pwdutils.c", "lib/randutils.c", "lib/strutils.c", "lib/strv.c", "lib/sysfs.c",
    },
    header_subdir = "libmount",
    header_templates = { { src = "libmount/src/libmount.h.in", dst = "libmount/libmount.h" } },
    install_headers = { { src = "libmount/src/libmount.h", dst = "libmount/libmount.h" } },
}
