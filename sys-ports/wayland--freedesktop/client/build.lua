-- Atomic `sys-ports/wayland--freedesktop/client` (Boundary #48 — direct cc, zero Meson/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "wayland-client",
    pc_name = "wayland-client",
    cmake_package = "WaylandClient",
    cmake_target = "Wayland::Client",
    protocol_kind = "client",
    sources = {
        "src/connection.c", "src/wayland-os.c", "src/wayland-util.c", "src/wayland-client.c",
    },
    install_headers = {
        "src/wayland-client.h", "src/wayland-client-core.h", "src/wayland-util.h",
    },
}
