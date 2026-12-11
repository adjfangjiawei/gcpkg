#include <catch2/catch_session.hpp>
#include <catch2/catch_test_macros.hpp>
TEST_CASE("no-main feature") { REQUIRE(true); }
int main(int argc, char *argv[]) { return Catch::Session().run(argc, argv); }
