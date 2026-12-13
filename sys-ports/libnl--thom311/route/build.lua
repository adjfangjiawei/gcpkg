-- Atomic `sys-ports/libnl--thom311/route` (Boundary #48 — direct cc, links atomic core).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "nl-route-3",
    pc_name = "libnl-route-3.0",
    cmake_package = "libnl3Route",
    cmake_target = "libnl::route",
    src_dir = "lib/route",
    recursive = true,
    install_headers = { { src = "include/netlink/route", dst = "netlink/route" } },
}
