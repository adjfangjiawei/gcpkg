-- gcc--gnu/gdc -- GNU D Compiler (GDC) frontend (gcc-only).
local external = require("gcpkg.build.external")

return external.declare {
    sdk = {
        env = "GCPKG_GDC_HOME",
        alt_env = { "GCC_ROOT", "GCPKG_GCC_HOME" },
        default = "/usr",
        url = "https://gdcproject.org",
        description = "GNU D Compiler (install via apt install gdc or set GCPKG_GDC_HOME)",
        probe = { "bin/gdc" },
        includes = { "include" },
        libdirs = { "lib", "lib64", "lib/x86_64-linux-gnu" },
        binaries = { "bin" },
        libs = { "gphobos" },
    },
}
