-- msvc--microsoft 14.42 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    sdk = {
        env = "GCPKG_MSVC_HOME",
        alt_env = { "VCToolsInstallDir", "MSVC_ROOT" },
        default = "C:/Program Files/Microsoft Visual Studio/2022/BuildTools/VC/Tools/MSVC",
        url = "https://visualstudio.microsoft.com/visual-cpp-build-tools/",
        description = "Microsoft Visual C++ (MSVC) Build Tools & CRT (native Windows or xwin sysroot)",
        probe = { "include/vcruntime.h" },
        includes = { "include" },
        libdirs = { "lib/x64", "lib/x86" },
        binaries = { "bin/Hostx64/x64" },
        libs = {},
    },
}
