-- speedmanager--telekom 1.0 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    sdk = {
        env = "GCPKG_SPEEDMANAGER_HOME",
        alt_env = {},
        default = "C:/Program Files/SpeedManager",
        url = "https://www.telekom.de",
        description = "SpeedManager network bandwidth monitor and connection manager application",
        probe = { "SpeedManager.exe" },
        includes = {},
        libdirs = {},
        binaries = { "." },
        libs = {},
    },
}
