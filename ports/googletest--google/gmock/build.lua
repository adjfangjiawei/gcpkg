-- gmock 1.15.2 -- atomic GoogleMock mocking library (depends on gtest).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "googletest--google/gmock", version = "1.15.2", license = "BSD-3-Clause",
    homepage = "https://google.github.io/googletest/",
    description = "Atomic GoogleMock mocking framework library (depends on gtest)",
    source = { url = "https://codeload.github.com/google/googletest/tar.gz/refs/tags/v1.15.2", strip = 1 },
    dependencies = { "googletest--google/gtest" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, l in ipairs({ "libgtest.a", "libgtest_main.a", "libgtest.so", "libgtest_main.so" }) do
            fs.rm(util.join(ctx.prefix, "lib", l))
        end
        fs.rm(util.join(ctx.prefix, "include", "gtest"))
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "gmock", "gmock_main" }, link_flags = { "-lpthread" }, binaries = {} },
}
