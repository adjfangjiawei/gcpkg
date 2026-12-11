#include <iostream>
#include <imgui.h>
#include <imgui_impl_opengl3.h>

int main() {
    auto fn = &ImGui_ImplOpenGL3_Shutdown;
    std::cout << "imgui-opengl3 backend symbol=" << (fn != nullptr) << " version=" << ImGui::GetVersion() << "\n";
    return 0;
}
