#include <catch2/catch_session.hpp>
#include <catch2/catch_test_macros.hpp>
#include <iostream>

TEST_CASE("arithmetic", "[core]") {
    REQUIRE(6 * 7 == 42);
}

int main(int argc, char *argv[]) {
    std::cout << "Running Catch2 with custom main()\n";
    return Catch::Session().run(argc, argv);
}
