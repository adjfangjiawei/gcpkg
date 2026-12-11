#include <ftest.h>

TEST(MathSuite, Addition) {
    EXPECT_EQ(2 + 2, 4);
    EXPECT_NE(2 + 2, 5);
}

TEST(MathSuite, Multiplication) {
    EXPECT_EQ(6 * 7, 42);
    EXPECT_TRUE(10 > 3);
}

int main() {
    return ftest::run_all_tests();
}
