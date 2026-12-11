-- oneapi/sdk 2025.0 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    name = "oneapi/sdk",
    version = "2025.0",
    license = "Proprietary",
    homepage = "https://www.intel.com/content/www/us/en/developer/tools/oneapi/base-toolkit.html",
    description = "Intel oneAPI Base Toolkit external SDK (MKL, IPP, DPC++ compiler)",
    abi_surface = "tool",

    dependencies = {},
    sdk = {
        env = "GCPKG_ONEAPI_HOME",
        alt_env = { "ONEAPI_ROOT" },
        default = "/opt/intel/oneapi",
        url = "https://www.intel.com/content/www/us/en/developer/tools/oneapi/base-toolkit-download.html",
        description = "Intel oneAPI Base Toolkit external SDK (MKL, IPP, DPC++ compiler)",
        probe = { "setvars.sh" },
        includes = { "mkl/latest/include", "ipp/latest/include" },
        libdirs = { "mkl/latest/lib", "ipp/latest/lib" },
        binaries = { "compiler/latest/bin" },
        libs = { "mkl_rt", "ipps", "ippi", "ippcore" },
    },
}
