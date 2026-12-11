#include <ftxui/screen/color.hpp>
#include <ftxui/screen/screen.hpp>
#include <iostream>

int main() {
    ftxui::Screen s(4, 1);
    s.PixelAt(0, 0).background_color = ftxui::Color::RGB(255, 128, 0);
    s.PixelAt(0, 0).character = "#";
    auto out = s.ToString();
    if (out.empty()) return 1;
    std::cout << "ftxui-screen RGB palette OK: len=" << out.size() << "\n";
    return 0;
}
