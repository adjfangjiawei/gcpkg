#include <ftxui/screen/color.hpp>
#include <ftxui/screen/screen.hpp>
#include <iostream>
#include <string>

int main() {
    auto screen = ftxui::Screen::Create(ftxui::Dimension::Fixed(16), ftxui::Dimension::Fixed(3));
    const std::string title = "gcpkg";
    for (size_t i = 0; i < title.size(); ++i) {
        auto &px = screen.PixelAt(static_cast<int>(i + 2), 1);
        px.character = std::string(1, title[i]);
        px.bold = true;
        px.foreground_color = ftxui::Color::Green;
    }
    std::string rendered = screen.ToString();
    if (rendered.find("g") == std::string::npos) return 1;
    std::cout << "ftxui-screen box OK: rendered_bytes=" << rendered.size() << "\n";
    return 0;
}
