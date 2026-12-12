-- gcc--gnu 14.2.0 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    sdk = {
        env = "GCPKG_GCC_HOME",
        alt_env = { "GCC_ROOT" },
        default = "/usr",
        url = "https://gcc.gnu.org/releases.html",
        description = "GNU Compiler Collection (GCC) toolchain umbrella",
        probe = { "bin/gcc", "bin/g++" },
        includes = { "include" },
        libdirs = { "lib", "lib64" },
        binaries = { "bin" },
        libs = {},
    },
}
