-- imgui-sdl2 1.91.8 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "backends/imgui_impl_sdl2.h", dst = "imgui/backends/imgui_impl_sdl2.h" }, { src = "backends/imgui_impl_sdl2.cpp", dst = "imgui/backends/imgui_impl_sdl2.cpp" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
