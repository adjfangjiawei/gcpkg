-- x265 3.4 -- gcpkg port definition.
-- Static HEVC encoder; CLI/shared library and optional host SDKs disabled.
-- License files are installed under share/doc/x265 by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "x265--videolan",
    version = "3.4",
    license = "GPL-2.0-or-later",
    homepage = "https://www.videolan.org/developers/x265.html",
    description = "x265 3.4 static HEVC encoder source port for FFmpeg",
    source = { url = "https://codeload.github.com/videolan/x265/tar.gz/refs/tags/3.4", sha256 = "544d147bf146f8994a7bf8521ed878c93067ea1c7c6e93ab602389be3117eaaf", strip = 1 },
    dependencies = {},
    pre_build = function(ctx)
        local cmake_lists = util.join(ctx.src, "source", "CMakeLists.txt")
        assert(fs.isfile(cmake_lists), "x265 source/CMakeLists.txt is missing")
        local text = fs.read(cmake_lists)
        for _, r in ipairs({
            { "cmake_policy(SET CMP0025 OLD)", "cmake_policy(SET CMP0025 NEW)" },
            { "cmake_policy(SET CMP0054 OLD)", "cmake_policy(SET CMP0054 NEW)" },
        }) do
            local start, finish = text:find(r[1], 1, true)
            if start then
                text = text:sub(1, start - 1) .. r[2] .. text:sub(finish + 1)
            else
                assert(text:find(r[2], 1, true), "x265 policy is neither OLD nor NEW: " .. r[1])
            end
        end
        fs.write(cmake_lists, text)
    end,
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
