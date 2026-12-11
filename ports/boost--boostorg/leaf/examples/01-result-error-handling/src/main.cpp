#include <boost/leaf.hpp>
#include <cassert>
#include <iostream>
namespace leaf = boost::leaf;
struct DivZero {};
static leaf::result<int> safe_div(int a, int b) {
    if (b == 0) return leaf::new_error(DivZero{});
    return a / b;
}
int main() {
    int ok = leaf::try_handle_all([&]() -> leaf::result<int> {
        BOOST_LEAF_AUTO(v, safe_div(84, 2));
        return v;
    }, [](DivZero) { return -1; });
    int err = leaf::try_handle_all([&]() -> leaf::result<int> {
        return safe_div(10, 0);
    }, [](DivZero) { return -99; });
    assert(ok == 42 && err == -99);
    std::cout << "Boost.LEAF ok=" << ok << " err=" << err << "\n";
    return 0;
}
