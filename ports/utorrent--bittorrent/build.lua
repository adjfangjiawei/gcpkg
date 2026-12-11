-- utorrent--bittorrent 3.6 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    name = "utorrent--bittorrent",
    version = "3.6",
    license = "Proprietary",
    homepage = "https://www.utorrent.com",
    description = "uTorrent BitTorrent client desktop application",
    abi_surface = "tool",

    dependencies = {},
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
