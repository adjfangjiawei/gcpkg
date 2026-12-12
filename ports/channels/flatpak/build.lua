-- channels/flatpak -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "flatpak",
    version = "1.0.0",
    homepage = "https://flatpak.org/",
    description = "Linux Flatpak desktop application install channel plugin",
}
