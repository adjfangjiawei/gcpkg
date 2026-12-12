-- channels/vcpkg -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "vcpkg",
    version = "1.0.0",
    homepage = "https://vcpkg.io/",
    description = "vcpkg installed-tree import channel plugin",
}
