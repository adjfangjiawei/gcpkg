-- channels/zypper -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "zypper",
    version = "1.0.0",
    homepage = "https://github.com/openSUSE/zypper",
    description = "openSUSE Zypper install channel plugin",
}
