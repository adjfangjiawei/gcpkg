-- qv2ray--qv2ray 2.7.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "qv2ray--qv2ray",
    version = "2.7.0",
    license = "GPL-3.0-only",
    homepage = "https://github.com/Qv2ray/Qv2ray",
    description = "Qv2ray cross-platform Qt GUI client for V2Ray/Xray",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/Qv2ray/Qv2ray/tar.gz/refs/tags/v2.7.0",
        strip = 1,
    },
    dependencies = { "qt/base", "openssl" },
    cmake = {
        defines = {
            QV2RAY_DISABLE_AUTO_UPDATE = "ON",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
