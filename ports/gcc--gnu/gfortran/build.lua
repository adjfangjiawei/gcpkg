-- gcc--gnu/gfortran -- GNU Fortran compiler & libgfortran runtime (gcc-only shared default).
local external = require("gcpkg.build.external")

return external.declare {
    name = "gcc--gnu/gfortran",
    version = "14.2.0",
    license = "GPL-3.0-with-GCC-exception",
    homepage = "https://gcc.gnu.org/fortran/",
    description = "GNU Fortran (gfortran) compiler and libgfortran shared runtime",
    abi_surface = "c",
    compiler_policy = "gcc-only",
    dependencies = { "gcc--gnu" },
    sdk = {
        env = "GCPKG_GFORTRAN_HOME",
        alt_env = { "GCC_ROOT", "GCPKG_GCC_HOME" },
        default = "/usr",
        url = "https://gcc.gnu.org/fortran/",
        description = "GNU Fortran compiler (install via apt install gfortran or set GCPKG_GFORTRAN_HOME)",
        probe = { "bin/gfortran" },
        includes = { "include" },
        libdirs = { "lib", "lib64", "lib/x86_64-linux-gnu" },
        binaries = { "bin" },
        libs = { "gfortran" },
    },
}
