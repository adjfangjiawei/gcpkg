#include <entt/entt.hpp>
#include <iostream>

struct DamageEvent { int amount; };
struct Listener {
    int total = 0;
    void on_damage(const DamageEvent &e) { total += e.amount; }
};

int main() {
    entt::dispatcher disp;
    Listener l;
    disp.sink<DamageEvent>().connect<&Listener::on_damage>(l);
    disp.trigger(DamageEvent{15});
    disp.enqueue<DamageEvent>(27);
    disp.update();
    if (l.total != 42) return 1;
    std::cout << "entt dispatcher OK: total=" << l.total << "\n";
    return 0;
}
