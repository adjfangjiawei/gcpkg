#define DOCTEST_CONFIG_IMPLEMENT_WITH_MAIN
#include <doctest/doctest.h>
TEST_CASE("math operations") {
    int x = 6;
    SUBCASE("multiply") { CHECK(x * 7 == 42); }
    SUBCASE("add") { CHECK(x + 4 == 10); }
}
