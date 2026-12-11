-- usrsctp 0.9.5.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "usrsctp--sctplab",
    version = "0.9.5.0",
    license = "BSD-3-Clause",
    homepage = "https://github.com/sctplab/usrsctp",
    description = "Portable userland SCTP stack used by WebRTC data channels",
    source = {
        url = "https://codeload.github.com/sctplab/usrsctp/tar.gz/refs/tags/0.9.5.0",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "usrsctp" },
        binaries = {},
    },
}
