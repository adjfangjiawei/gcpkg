-- channels/choco -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "choco",
    version = "1.0.0",
    homepage = "https://chocolatey.org/",
    description = "Windows Chocolatey install channel plugin",
}
