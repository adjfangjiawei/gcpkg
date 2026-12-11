-- cpu-z--cpuid 2.15 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    name = "cpu-z--cpuid",
    version = "2.15",
    license = "Proprietary",
    homepage = "https://www.cpuid.com/softwares/cpu-z.html",
    description = "CPUID CPU-Z hardware system profiler application",
    abi_surface = "tool",

    dependencies = {},
    sdk = {
        env = "GCPKG_CPUZ_HOME",
        alt_env = {},
        default = "C:/Program Files/CPUID/CPU-Z",
        url = "https://www.cpuid.com/softwares/cpu-z.html",
        description = "CPUID CPU-Z hardware system profiler application",
        probe = { "cpuz.exe" },
        includes = {},
        libdirs = {},
        binaries = { "." },
        libs = {},
    },
}
