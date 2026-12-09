-- X.Org X server (Xorg / Xvfb / Xephyr)
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    name = "xserver",
    version = "21.1.16",
    description = "X.Org X server (Xorg / Xvfb / Xephyr)",
    license = "MIT",
    homepage = "https://www.x.org",
    source = {
        url = "https://www.x.org/archive/individual/xserver/xorg-server-21.1.16.tar.xz",
        sha256 = "b14a116d2d805debc5b5b2aac505a279e69b217dae2fae2dfcb62400471a9970",
        strip = 1,
    },
    dependencies = { "xorgproto", "libX11", "libxcb", "libXau", "libXdmcp", "pixman", "libdrm", "libpciaccess", "dbus", "openssl", "libxkbcommon", "fontutil" },
    meson = {
        options = {},
        auto_features = "disabled",
    },
    exports = {
      includes = { "@PREFIX@/include/xorg", "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      binaries = { "@PREFIX@/bin" }
    },
}
