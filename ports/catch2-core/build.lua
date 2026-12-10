-- catch2-core 3.7.1 -- atomic Catch2 core test library (without Catch2WithMain).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "catch2-core",
    version = "3.7.1",
    license = "BSL-1.0",
    homepage = "https://github.com/catchorg/Catch2",
    description = "Atomic Catch2 v3 core test framework library (libCatch2, bring your own main)",
    source = {
        url = "https://codeload.github.com/catchorg/Catch2/tar.gz/refs/tags/v3.7.1",
        strip = 1,
    },
    dependencies = {},
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            if f:match("^libCatch2Main") then
                fs.rm(util.join(libdir, f))
            end
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Catch2" },
        binaries = {},
    },
}
