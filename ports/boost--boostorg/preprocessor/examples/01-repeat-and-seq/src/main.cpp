#include <boost/preprocessor/repetition/repeat.hpp>
#include <boost/preprocessor/seq/for_each.hpp>
#include <cassert>
#include <iostream>
#define ADD_VAL(z, n, data) + (n + 1)
#define PRINT_ITEM(r, data, elem) sum += elem;
int main() {
    int total = 0 BOOST_PP_REPEAT(5, ADD_VAL, _);
    int sum = 0;
    BOOST_PP_SEQ_FOR_EACH(PRINT_ITEM, _, (10)(20)(12))
    assert(total == 15 && sum == 42);
    std::cout << "Boost.PP total=" << total << " sum=" << sum << "\n";
    return 0;
}
