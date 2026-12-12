-- channels/macports -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "macports",
    version = "1.0.0",
    homepage = "https://www.macports.org/",
    description = "macOS MacPorts install channel plugin",
}
