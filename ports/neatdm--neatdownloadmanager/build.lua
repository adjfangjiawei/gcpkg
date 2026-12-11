-- neatdm--neatdownloadmanager 1.4 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    name = "neatdm--neatdownloadmanager",
    version = "1.4",
    license = "Proprietary",
    homepage = "https://www.neatdownloadmanager.com",
    description = "Neat Download Manager lightweight multi-connection HTTP/HTTPS download accelerator",
    abi_surface = "tool",

    dependencies = {},
    sdk = {
        env = "GCPKG_NEATDM_HOME",
        alt_env = {},
        default = "C:/Program Files (x86)/Neat Download Manager",
        url = "https://www.neatdownloadmanager.com/index.php/en/",
        description = "Neat Download Manager lightweight multi-connection HTTP/HTTPS download accelerator",
        probe = { "NeatDM.exe" },
        includes = {},
        libdirs = {},
        binaries = { "." },
        libs = {},
    },
}
