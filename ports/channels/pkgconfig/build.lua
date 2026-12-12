-- channels/pkgconfig -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "pkgconfig",
    version = "1.0.0",
    homepage = "https://www.freedesktop.org/wiki/Software/pkg-config/",
    description = "pkg-config installed-library query channel plugin",
}
