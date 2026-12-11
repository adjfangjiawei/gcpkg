#include <catch2/catch_test_macros.hpp>
#include <catch2/matchers/catch_matchers_string.hpp>
#include <string>

SCENARIO("vectors can be resized", "[vector]") {
    GIVEN("a vector with items") {
        std::vector<int> v(5, 1);
        WHEN("pushed back") {
            v.push_back(2);
            THEN("size increases") { REQUIRE(v.size() == 6); }
        }
    }
}
TEST_CASE("string matchers") {
    using Catch::Matchers::StartsWith;
    REQUIRE_THAT(std::string("gcpkg-catch2"), StartsWith("gcpkg"));
}
