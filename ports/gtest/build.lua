-- gtest 1.15.2 -- atomic GoogleTest core library (without GMock).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "gtest", version = "1.15.2", license = "BSD-3-Clause",
    homepage = "https://google.github.io/googletest/",
    description = "Atomic GoogleTest unit-testing library ONLY (no GMock)",
    source = { url = "https://codeload.github.com/google/googletest/tar.gz/refs/tags/v1.15.2", strip = 1 },
    dependencies = {},
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "gtest", "gtest_main" }, link_flags = { "-lpthread" }, binaries = {} },
}
