-- channels/system -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "system",
    version = "1.0.0",
    homepage = "https://github.com/adjfangjiawei/gcpkg",
    description = "Raw host system prefix (/usr or GCPKG_SYSTEM_PREFIX) channel plugin",
}
