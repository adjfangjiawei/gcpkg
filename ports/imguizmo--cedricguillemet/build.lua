-- imguizmo 1.83 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "imguizmo--cedricguillemet",
    version = "1.83",
    license = "MIT",
    homepage = "https://github.com/CedricGuillemet/ImGuizmo",
    description = "Immediate mode 3D gizmo for scene editing and other controls built on Dear ImGui",
    source = {
        url = "https://codeload.github.com/CedricGuillemet/ImGuizmo/tar.gz/refs/tags/1.83",
        strip = 1,
    },
    dependencies = { "imgui--ocornut" },
    header = {
        headers = { { src = "ImGuizmo.h" }, { src = "ImGuizmo.cpp" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
