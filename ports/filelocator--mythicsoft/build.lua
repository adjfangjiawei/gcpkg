-- filelocator--mythicsoft 2024 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    name = "filelocator--mythicsoft",
    version = "2024",
    license = "Proprietary",
    homepage = "https://www.mythicsoft.com/filelocatorlite/",
    description = "Mythicsoft FileLocator Lite/Pro fast full-text file search desktop utility",
    abi_surface = "tool",

    dependencies = {},
    sdk = {
        env = "GCPKG_FILELOCATOR_HOME",
        alt_env = {},
        default = "C:/Program Files/Mythicsoft/FileLocator Lite",
        url = "https://www.mythicsoft.com/filelocatorlite/download/",
        description = "Mythicsoft FileLocator Lite/Pro fast full-text file search desktop utility",
        probe = { "FileLocatorLite.exe" },
        includes = {},
        libdirs = {},
        binaries = { "." },
        libs = {},
    },
}
