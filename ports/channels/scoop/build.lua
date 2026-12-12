-- channels/scoop -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "scoop",
    version = "1.0.0",
    homepage = "https://scoop.sh/",
    description = "Windows Scoop install channel plugin",
}
