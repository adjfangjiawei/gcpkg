#include <iostream>
#include <imgui.h>
#include <imgui_impl_vulkan.h>

int main() {
    auto fn = &ImGui_ImplVulkan_Shutdown;
    std::cout << "imgui-vulkan backend symbol=" << (fn != nullptr) << " version=" << ImGui::GetVersion() << "\n";
    return 0;
}
