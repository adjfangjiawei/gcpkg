-- gcc--gnu/gdc -- GNU D Compiler (GDC) frontend (gcc-only).
local external = require("gcpkg.build.external")

return external.declare {
    name = "gcc--gnu/gdc",
    version = "14.2.0",
    license = "GPL-3.0-with-GCC-exception",
    homepage = "https://gdcproject.org",
    description = "GNU D Compiler (GDC) frontend and libgphobos runtime",
    abi_surface = "tool",
    compiler_policy = "gcc-only",
    dependencies = { "gcc--gnu" },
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
