-- channels/apt -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "apt",
    version = "1.0.0",
    homepage = "https://salsa.debian.org/apt-team/apt",
    description = "Debian/Ubuntu APT install channel plugin",
}
