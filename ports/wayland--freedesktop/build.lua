-- wayland 1.23.1 -- umbrella composing atomic Wayland components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "wayland--freedesktop", version = "1.23.1", license = "MIT",
    homepage = "https://wayland.freedesktop.org/",
    description = "Modular Wayland umbrella composing atomic wayland-scanner, wayland-client, wayland-server, and wayland-cursor",
    dependencies = { "wayland--freedesktop/scanner", "wayland--freedesktop/client", "wayland--freedesktop/server", "wayland--freedesktop/cursor" },
}
