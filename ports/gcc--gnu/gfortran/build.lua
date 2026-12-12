-- gcc--gnu/gfortran -- GNU Fortran compiler & libgfortran runtime (gcc-only shared default).
local external = require("gcpkg.build.external")

return external.declare {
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
