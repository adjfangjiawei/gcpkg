-- Atomic `sys-ports/libnl--thom311/core` (Boundary #48 — direct cc, zero Autotools/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "nl-3",
    pc_name = "libnl-3.0",
    cmake_package = "libnl3",
    cmake_target = "libnl::core",
    src_dir = "lib",
    recursive = false,
    install_version_h = true,
    install_headers = { { src = "include/netlink", dst = "netlink" } },
}
