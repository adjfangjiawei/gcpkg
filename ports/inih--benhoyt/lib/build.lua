-- libinih r58 -- atomic pure-C .INI parser library (ini.h + libinih, no C++ INIReader).
local recipe = require("gcpkg.recipe")

return recipe.meson {
    name = "inih--benhoyt/lib",
    version = "r58",
    license = "BSD-3-Clause",
    homepage = "https://github.com/benhoyt/inih",
    description = "Atomic pure-C .INI file parser library (libinih + ini.h)",
    source = {
        url = "https://codeload.github.com/benhoyt/inih/tar.gz/refs/tags/r58",
        sha256 = "e79216260d5dffe809bda840be48ab0eec7737b2bb9f02d2275c1b46344ea7b7",
        strip = 1,
    },
    dependencies = {},
    meson = {
        options = { with_INIReader = "false", distro_install = "true" },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "inih" },
        binaries = {},
    },
}
