-- openvr 2.15.6 -- gcpkg port definition.
-- ValveSoftware/openvr static SDK; OpenGR/OpenGR-IRIT was a typo and is not used.
-- License files are installed under share/doc/openvr by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")

return recipe.cmake {
    name = "openvr--valvesoftware",
    version = "2.15.6",
    license = "BSD-3-Clause",
    homepage = "https://github.com/ValveSoftware/openvr",
    description = "Valve OpenVR SDK static library and headers built from source",
    source = { url = "https://codeload.github.com/ValveSoftware/openvr/tar.gz/refs/tags/v2.15.6", sha256 = "e184cb625010fab7043a9d5e1e000fdeb3067a152bb3169ef53f64dfac37164c", strip = 1 },
    dependencies = {},
    cmake = {
        generator = "Ninja",
        defines = { CMAKE_INSTALL_LIBDIR = "lib" },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/openvr" },
        libdirs = { "@LIBDIR@" },
        libs = { "openvr_api" },
        binaries = {},
        link_flags = { "-ldl", "-lstdc++", "-lpthread" },
    },
    post_install = function(ctx) helpers.license(ctx, { "LICENSE" }) end,
}
