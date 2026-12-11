#include <boost/mp11.hpp>
#include <iostream>
#include <type_traits>
using namespace boost::mp11;
using L1 = mp_list<int, double, int, char>;
using U = mp_unique<L1>;
static_assert(mp_size<U>::value == 3, "unique size");
static_assert(std::is_same_v<mp_at_c<U, 1>, double>, "elem 1");
int main() {
    std::cout << "Boost.Mp11 unique size=" << mp_size<U>::value << "\n";
    return 0;
}
