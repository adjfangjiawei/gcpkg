-- Atomic `sys-ports/wayland--freedesktop/cursor` (Boundary #48 — direct cc, zero Meson/pruning).
local common = load_local("../_common.lua")
return common.library {
    lib_name = "wayland-cursor",
    pc_name = "wayland-cursor",
    cmake_package = "WaylandCursor",
    cmake_target = "Wayland::Cursor",
    sources = {
        "cursor/wayland-cursor.c", "cursor/os-compatibility.c", "cursor/xcursor.c",
    },
    install_headers = { "cursor/wayland-cursor.h" },
}
