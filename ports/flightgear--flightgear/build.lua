-- flightgear--flightgear 2024.1.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "flightgear--flightgear",
    version = "2024.1.1",
    license = "GPL-2.0-or-later",
    homepage = "https://www.flightgear.org",
    description = "FlightGear open-source cross-platform flight simulator",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/FlightGear/flightgear/tar.gz/refs/tags/v2024.1.1",
        strip = 1,
    },
    dependencies = { "zlib--madler", "curl", "boost--boostorg" },
    cmake = {
        defines = {
            ENABLE_TESTS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
