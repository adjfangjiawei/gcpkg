#include <thorvg.h>
#include <cstdio>

int main() {
    if (tvg::Initializer::init(0) != tvg::Result::Success) return 1;
    auto shape = tvg::Shape::gen();
    shape->appendRect(0, 0, 50, 50);
    shape->fill(255, 0, 0, 255);
    std::printf("thorvg shape created\n");
    tvg::Initializer::term();
    return 0;
}
