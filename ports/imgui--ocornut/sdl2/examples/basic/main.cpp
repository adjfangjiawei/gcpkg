#include <iostream>
#include <imgui.h>
#include <imgui_impl_sdl2.h>

int main() {
    auto fn = &ImGui_ImplSDL2_Shutdown;
    std::cout << "imgui-sdl2 backend symbol=" << (fn != nullptr) << " version=" << ImGui::GetVersion() << "\n";
    return 0;
}
