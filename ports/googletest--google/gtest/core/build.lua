-- gtest-core 1.15.2 -- atomic GoogleTest core library ONLY (no libgtest_main, no GMock).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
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
