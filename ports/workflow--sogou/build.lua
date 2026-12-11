-- workflow--sogou 1.1.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "workflow--sogou",
    version = "1.1.1",
    license = "Apache-2.0",
    homepage = "https://github.com/sogou/workflow",
    description = "Sogou C++ Parallel Computing and Asynchronous Networking Engine",

    source = {
        url = "https://codeload.github.com/sogou/workflow/tar.gz/refs/tags/v1.1.1",
        strip = 1,
    },
    dependencies = { "openssl", "zlib--madler" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            KAFKA = "n",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "workflow" },
        link_flags = { "-lpthread", "-ldl" },
    },
}
