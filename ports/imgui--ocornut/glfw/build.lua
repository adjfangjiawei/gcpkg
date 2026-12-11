-- imgui-glfw 1.91.8 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "imgui--ocornut/glfw",
    version = "1.91.8",
    license = "MIT",
    homepage = "https://github.com/ocornut/imgui",
    description = "Dear ImGui GLFW platform backend (atomic component)",
    source = {
        url = "https://codeload.github.com/ocornut/imgui/tar.gz/refs/tags/v1.91.8",
        strip = 1,
    },
    dependencies = { "imgui--ocornut/core", "glfw" },
    header = {
        headers = { { src = "backends/imgui_impl_glfw.h", dst = "imgui/backends/imgui_impl_glfw.h" }, { src = "backends/imgui_impl_glfw.cpp", dst = "imgui/backends/imgui_impl_glfw.cpp" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
