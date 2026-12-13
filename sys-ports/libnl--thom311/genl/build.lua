-- Atomic `sys-ports/libnl--thom311/genl` (Boundary #48 — 6 .c files via cc, links atomic core).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "nl-genl-3",
    pc_name = "libnl-genl-3.0",
    cmake_package = "libnl3Genl",
    cmake_target = "libnl::genl",
    src_dir = "lib/genl",
    recursive = false,
    install_headers = { { src = "include/netlink/genl", dst = "netlink/genl" } },
}
