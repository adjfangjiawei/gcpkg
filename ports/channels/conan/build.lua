-- channels/conan -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "conan",
    version = "1.0.0",
    homepage = "https://conan.io/",
    description = "Conan C/C++ package manager query/install channel plugin",
}
