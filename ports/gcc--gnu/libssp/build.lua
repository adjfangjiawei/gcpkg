-- gcc--gnu/libssp 14.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "gcc--gnu/libssp",
    version = "14.2.0",
    license = "GPL-3.0-with-GCC-exception",
    homepage = "https://gcc.gnu.org",
    description = "GCC Stack-Smashing Protector (libssp) runtime library",
    abi_surface = "c",
    compiler_policy = "gcc-only",
    source = {
        url = "https://ftp.gnu.org/gnu/gcc/gcc-14.2.0/gcc-14.2.0.tar.xz",
        strip = 1,
    },
    dependencies = {},

    autotools = {
        configure_args = { "--disable-dependency-tracking", "--disable-multilib" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ssp" },
    },
}
