-- imgui-opengl3 1.91.8 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "imgui--ocornut/opengl3",
    version = "1.91.8",
    license = "MIT",
    homepage = "https://github.com/ocornut/imgui",
    description = "Dear ImGui OpenGL 3 renderer backend (atomic component)",
    source = {
        url = "https://codeload.github.com/ocornut/imgui/tar.gz/refs/tags/v1.91.8",
        strip = 1,
    },
    dependencies = { "imgui--ocornut/core" },
    header = {
        headers = { { src = "backends/imgui_impl_opengl3.h", dst = "imgui/backends/imgui_impl_opengl3.h" }, { src = "backends/imgui_impl_opengl3.cpp", dst = "imgui/backends/imgui_impl_opengl3.cpp" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
