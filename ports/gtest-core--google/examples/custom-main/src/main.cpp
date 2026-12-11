#include <gtest/gtest.h>

TEST(CoreSuite, Arithmetic) {
    EXPECT_EQ(3 + 4, 7);
    ASSERT_TRUE(10 > 2);
}

int main(int argc, char **argv) {
    ::testing::InitGoogleTest(&argc, argv);
    return RUN_ALL_TESTS();
}
