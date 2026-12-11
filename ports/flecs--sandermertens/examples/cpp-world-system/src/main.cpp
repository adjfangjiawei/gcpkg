#include <flecs.h>
#include <iostream>

struct Pos { float x, y; };
struct Vel { float x, y; };

int main() {
    flecs::world ecs;
    auto e = ecs.entity("Bob").set<Pos>({0, 0}).set<Vel>({3, 4});
    ecs.system<Pos, const Vel>().each([](Pos &p, const Vel &v) {
        p.x += v.x;
        p.y += v.y;
    });
    ecs.progress();
    const Pos &p = e.get<Pos>();
    if (p.x != 3.f || p.y != 4.f) return 1;
    std::cout << "flecs C++ system OK: Bob=(" << p.x << ", " << p.y << ")\n";
    return 0;
}
