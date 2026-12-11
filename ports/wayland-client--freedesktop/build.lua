-- wayland-client 1.23.1 -- atomic Wayland component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.meson {
    name = "wayland-client--freedesktop", version = "1.23.1", license = "MIT",
    homepage = "https://wayland.freedesktop.org/",
    description = "Wayland atomic client protocol library (libwayland-client)",
    source = { url = "https://gitlab.freedesktop.org/wayland/wayland/-/releases/1.23.1/downloads/wayland-1.23.1.tar.xz", strip = 1 },
    dependencies = { "wayland-scanner--freedesktop", "libffi", "expat--libexpat" },
    meson = { args = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "wayland-server", "wayland-cursor", "wayland-egl" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") then fs.rm(util.join(ctx.prefix, "lib", f)) end
            end
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", other .. ".pc"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "wayland-client" }, binaries = { "@PREFIX@/bin" } },
}
