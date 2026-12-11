#include <catch2/catch_session.hpp>
#include <catch2/catch_test_macros.hpp>
TEST_CASE("cmake_core") { CHECK(1 + 1 == 2); }
int main(int argc, char *argv[]) { return Catch::Session().run(argc, argv); }
