-- x265 3.4 -- gcpkg port definition.
-- Static HEVC encoder; CLI/shared library and optional host SDKs disabled.
-- License files are installed under share/doc/x265 by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")

return recipe.cmake {
    name = "x265",
    version = "3.4",
    license = "GPL-2.0-or-later",
    homepage = "https://www.videolan.org/developers/x265.html",
    description = "x265 3.4 static HEVC encoder source port for FFmpeg",
    source = { url = "https://codeload.github.com/videolan/x265/tar.gz/refs/tags/3.4", sha256 = "544d147bf146f8994a7bf8521ed878c93067ea1c7c6e93ab602389be3117eaaf", strip = 1 },
    dependencies = {},
    pre_build = function(ctx) helpers.patch_x265_cmake_policies(ctx) end,
    cmake = {
        generator = "Ninja",
        source = "source",
        defines = { CMAKE_INSTALL_LIBDIR = "lib", LIB_INSTALL_DIR = "lib" },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "x265" },
        binaries = {},
        link_flags = { "-lstdc++", "-lm", "-lpthread", "-ldl" },
    },
    post_install = function(ctx) helpers.license(ctx, { "COPYING" }) end,
}
