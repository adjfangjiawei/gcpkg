#include <imgui/imgui.h>
#include <iostream>

int main() {
    ImGui::CreateContext();
    ImGuiIO &io = ImGui::GetIO();
    io.DisplaySize = ImVec2(800, 600);
    unsigned char *pixels = nullptr;
    int w = 0, h = 0;
    io.Fonts->GetTexDataAsRGBA32(&pixels, &w, &h);
    ImGui::NewFrame();
    ImGui::Begin("Hello gcpkg");
    ImGui::Text("Headless ImGui frame");
    ImGui::End();
    ImGui::Render();
    ImDrawData *dd = ImGui::GetDrawData();
    int lists = dd ? dd->CmdListsCount : 0;
    ImGui::DestroyContext();
    if (lists <= 0) return 1;
    std::cout << "imgui-core headless render OK: version=" << IMGUI_VERSION
              << " cmd_lists=" << lists << "\n";
    return 0;
}
