#include <ftest.h>
TEST(Basic, Pass) { EXPECT_TRUE(true); }
int main() { return ftest::run_all_tests(); }
