#include <entt/entt.hpp>
#include <cassert>
#include <iostream>

struct Position { float x, y; };
struct Velocity { float dx, dy; };

int main() {
    entt::registry reg;
    for (int i = 0; i < 10; ++i) {
        auto e = reg.create();
        reg.emplace<Position>(e, float(i), 0.0f);
        if (i % 2 == 0) reg.emplace<Velocity>(e, 1.5f, 2.0f);
    }
    int moved = 0;
    auto view = reg.view<Position, const Velocity>();
    view.each([&](auto &pos, const auto &vel) {
        pos.x += vel.dx;
        pos.y += vel.dy;
        ++moved;
    });
    assert(moved == 5);
    std::cout << "entt ECS view verified: moved=" << moved << "\n";
    return 0;
}
