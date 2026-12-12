-- channels/apk -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "apk",
    version = "1.0.0",
    homepage = "https://gitlab.alpinelinux.org/alpine/apk-tools",
    description = "Alpine Linux APK install channel plugin",
}
