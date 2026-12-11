#include <tracy/Tracy.hpp>
#include <cstdio>

int main() {
    ZoneScoped;
    int sum = 0;
    for (int i = 1; i <= 10; ++i) sum += i;
    std::printf("tracy zone ok sum=%d\n", sum);
    return sum == 55 ? 0 : 1;
}
