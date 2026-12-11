-- ZeroMQ (libzmq) 4.3.5 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libzmq--zeromq",
    version = "4.3.5",
    license = "MPL-2.0",
    homepage = "https://zeromq.org",
    description = "ZeroMQ lightweight high-performance asynchronous messaging library",
    source = {
        url = "https://github.com/zeromq/libzmq/releases/download/v4.3.5/zeromq-4.3.5.tar.gz",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "zmq" },
        binaries = {},
    },
}
