-- utorrent--bittorrent 3.6 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    sdk = {
        env = "GCPKG_UTORRENT_HOME",
        alt_env = {},
        default = "C:/Users/Administrator/AppData/Roaming/uTorrent",
        url = "https://www.utorrent.com/downloads/win/",
        description = "uTorrent BitTorrent client desktop application",
        probe = { "uTorrent.exe" },
        includes = {},
        libdirs = {},
        binaries = { "." },
        libs = {},
    },
}
