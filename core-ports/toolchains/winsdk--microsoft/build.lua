-- winsdk--microsoft 10.0.26100 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    sdk = {
        env = "GCPKG_WINSDK_HOME",
        alt_env = { "WindowsSdkDir", "WINSDK_ROOT" },
        default = "C:/Program Files (x86)/Windows Kits/10",
        url = "https://developer.microsoft.com/en-us/windows/downloads/windows-sdk/",
        description = "Microsoft Windows SDK headers, libraries, and tools (native Windows or xwin sysroot)",
        probe = { "Include" },
        includes = { "Include" },
        libdirs = { "Lib" },
        binaries = { "bin" },
        libs = {},
    },
}
