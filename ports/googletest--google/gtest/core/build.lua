-- gtest-core 1.15.2 -- atomic GoogleTest core library ONLY (no libgtest_main, no GMock).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "googletest--google/gtest/core",
    version = "1.15.2",
    license = "BSD-3-Clause",
    homepage = "https://google.github.io/googletest/",
    description = "Atomic GoogleTest core library ONLY (libgtest without gtest_main or GMock)",
    source = { url = "https://codeload.github.com/google/googletest/tar.gz/refs/tags/v1.15.2", strip = 1 },
    dependencies = {},
    cmake = { generator = "Ninja", defines = { BUILD_GMOCK = "OFF", INSTALL_GTEST = "ON" } },
    post_install = function(ctx)
        for _, f in ipairs({ "libgtest_main.a", "libgtest_main.so" }) do
            local p = util.join(ctx.prefix, "lib", f)
            if fs.isfile(p) then fs.rm(p) end
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "gtest" },
        link_flags = { "-lpthread" },
        binaries = {},
    },
}
