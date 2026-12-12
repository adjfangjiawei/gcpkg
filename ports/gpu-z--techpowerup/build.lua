-- gpu-z--techpowerup 2.64 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    sdk = {
        env = "GCPKG_GPUZ_HOME",
        alt_env = {},
        default = "C:/Program Files (x86)/GPU-Z",
        url = "https://www.techpowerup.com/download/techpowerup-gpu-z/",
        description = "TechPowerUp GPU-Z graphics card & GPU telemetry utility",
        probe = { "GPU-Z.exe" },
        includes = {},
        libdirs = {},
        binaries = { "." },
        libs = {},
    },
}
