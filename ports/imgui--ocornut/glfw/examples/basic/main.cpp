#include <iostream>
#include <imgui.h>
#include <imgui_impl_glfw.h>

int main() {
    auto fn = &ImGui_ImplGlfw_Shutdown;
    std::cout << "imgui-glfw backend symbol=" << (fn != nullptr) << " version=" << ImGui::GetVersion() << "\n";
    return 0;
}
