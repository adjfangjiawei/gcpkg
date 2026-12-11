#include <magic_enum/magic_enum.hpp>
#include <cstdio>

enum class Color { Red, Green, Blue };

int main() {
    auto name = magic_enum::enum_name(Color::Green);
    auto val = magic_enum::enum_cast<Color>("Blue");
    std::printf("magic_enum name=%.*s cast_ok=%d\n", (int)name.size(), name.data(), (int)val.has_value());
    return (name == "Green" && val && *val == Color::Blue) ? 0 : 1;
}
