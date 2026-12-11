-- implot 0.16 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "implot--epezent",
    version = "0.16",
    license = "MIT",
    homepage = "https://github.com/epezent/implot",
    description = "Immediate mode 2D plotting library for Dear ImGui",
    source = {
        url = "https://codeload.github.com/epezent/implot/tar.gz/refs/tags/v0.16",
        strip = 1,
    },
    dependencies = { "imgui--ocornut" },
    header = {
        headers = { { src = "implot.h" }, { src = "implot_internal.h" }, { src = "implot.cpp" }, { src = "implot_items.cpp" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
