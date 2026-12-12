-- openvr 2.15.6 -- gcpkg port definition.
-- ValveSoftware/openvr static SDK; OpenGR/OpenGR-IRIT was a typo and is not used.
-- License files are installed under share/doc/openvr by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")

return recipe.cmake {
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
