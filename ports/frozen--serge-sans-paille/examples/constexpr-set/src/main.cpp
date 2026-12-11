#include <frozen/set.h>
#include <iostream>

constexpr frozen::set<int, 4> kPrimes = {2, 3, 5, 7};
static_assert(kPrimes.count(5) == 1 && kPrimes.count(4) == 0, "prime set");

int main() {
    std::cout << "frozen constexpr set OK: size=" << kPrimes.size() << "\n";
    return 0;
}
