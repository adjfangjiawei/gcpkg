-- Atomic `sys-ports/wayland--freedesktop/server` (Boundary #48 — direct cc, zero Meson/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "wayland-server",
    pc_name = "wayland-server",
    cmake_package = "WaylandServer",
    cmake_target = "Wayland::Server",
    protocol_kind = "server",
    sources = {
        "src/connection.c", "src/wayland-os.c", "src/wayland-util.c", "src/wayland-shm.c",
        "src/event-loop.c", "src/wayland-server.c",
    },
    install_headers = {
        "src/wayland-server.h", "src/wayland-server-core.h", "src/wayland-util.h",
    },
}
