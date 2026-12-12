#include <boost/ut.hpp>

int main() {
    using namespace boost::ut;
    "arithmetic"_test = [] {
        expect(1_i + 2 == 3);
        expect(7_i * 6 == 42);
    };
    return 0;
}
