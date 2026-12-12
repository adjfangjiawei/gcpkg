-- channels/pacman -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "pacman",
    version = "1.0.0",
    homepage = "https://archlinux.org/pacman/",
    description = "Arch Linux / MSYS2 Pacman install channel plugin",
}
