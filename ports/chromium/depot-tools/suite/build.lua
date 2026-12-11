-- depot-tools-suite -- complete self-contained Chromium build toolchain umbrella.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/depot-tools/suite",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/chromium/tools/depot_tools",
    description = "Complete Chromium developer toolchain umbrella (depot-tools, gn, ninja, cmake, pkgconf, ccache)",
    dependencies = { "chromium/depot-tools", "gn--timniederhausen", "ninja--ninja-build", "cmake--kitware[binary]", "pkgconf" },
}
