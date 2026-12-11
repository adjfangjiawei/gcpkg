-- wayland-server 1.23.1 -- atomic Wayland component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.meson {
    name = "wayland--freedesktop/server", version = "1.23.1", license = "MIT",
    homepage = "https://wayland.freedesktop.org/",
    description = "Wayland atomic compositor server protocol library (libwayland-server)",
    source = { url = "https://gitlab.freedesktop.org/wayland/wayland/-/releases/1.23.1/downloads/wayland-1.23.1.tar.xz", strip = 1 },
    dependencies = { "wayland--freedesktop/scanner", "libffi", "expat--libexpat" },
    meson = { args = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "wayland-client", "wayland-cursor", "wayland-egl" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") then fs.rm(util.join(ctx.prefix, "lib", f)) end
            end
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", other .. ".pc"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "wayland-server" }, binaries = { "@PREFIX@/bin" } },
}
