-- channels/github -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "github",
    version = "1.0.0",
    homepage = "https://github.com/",
    description = "GitHub direct source/release auto-build channel plugin (github:owner/repo@ref)",
}
