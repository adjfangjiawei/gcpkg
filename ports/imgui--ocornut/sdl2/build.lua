-- imgui-sdl2 1.91.8 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "imgui--ocornut/sdl2",
    version = "1.91.8",
    license = "MIT",
    homepage = "https://github.com/ocornut/imgui",
    description = "Dear ImGui SDL2 platform backend (atomic component)",
    source = {
        url = "https://codeload.github.com/ocornut/imgui/tar.gz/refs/tags/v1.91.8",
        strip = 1,
    },
    dependencies = { "imgui--ocornut/core", "sdl2--libsdl-org" },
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
