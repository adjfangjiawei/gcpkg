#include <iostream>
#include <imgui.h>

int main() {
    IMGUI_CHECKVERSION();
    ImGuiContext* ctx = ImGui::CreateContext();
    std::cout << "imgui version=" << ImGui::GetVersion() << "\n";
    ImGui::DestroyContext(ctx);
    return 0;
}
