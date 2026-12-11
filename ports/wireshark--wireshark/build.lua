-- wireshark--wireshark 5.0.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "wireshark--wireshark",
    version = "5.0.0",
    license = "GPL-2.0-or-later",
    homepage = "https://www.wireshark.org",
    description = "Wireshark network protocol analyzer (tshark/wireshark & libwireshark)",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/wireshark/wireshark/tar.gz/refs/tags/v5.0.0",
        strip = 1,
    },
    dependencies = { "glib--gnome/core", "libpcap--tcpdump", "zlib--madler", "libgcrypt--gnupg" },
    cmake = {
        defines = {
            BUILD_wireshark = "OFF",
            BUILD_tshark = "ON",
            ENABLE_QT5 = "OFF",
            ENABLE_QT6 = "OFF",
            ENABLE_LUA = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "wireshark", "wiretap", "wsutil" },
        binaries = { "@PREFIX@/bin" },
    },
}
