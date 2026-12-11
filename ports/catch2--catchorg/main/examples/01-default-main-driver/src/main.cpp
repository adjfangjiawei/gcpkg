#include <catch2/catch_test_macros.hpp>
TEST_CASE("default main works", "[main]") {
    SECTION("addition") { REQUIRE(2 + 2 == 4); }
    SECTION("multiplication") { REQUIRE(3 * 5 == 15); }
}
