#include <nameof.hpp>
#include <cstdio>

struct Widget { int width; };

int main() {
    Widget w{10};
    auto tn = NAMEOF_TYPE(Widget);
    auto vn = NAMEOF(w.width);
    std::printf("nameof type=%.*s var=%.*s\n", (int)tn.size(), tn.data(), (int)vn.size(), vn.data());
    return (tn == "Widget" && vn == "width") ? 0 : 1;
}
