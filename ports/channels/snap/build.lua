-- channels/snap -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "snap",
    version = "1.0.0",
    homepage = "https://snapcraft.io/",
    description = "Linux Snap package install channel plugin",
}
