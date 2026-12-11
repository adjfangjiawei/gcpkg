-- networking-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "networking-suite--curl",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://curl.se",
    description = "Modular umbrella bundle for C/C++ networking and protocols (asio, enet, kcp, llhttp, c-ares, libuv, curl, nghttp2, libzmq, nng)",
    dependencies = {  },
}
