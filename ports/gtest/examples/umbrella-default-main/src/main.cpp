#include <gtest/gtest.h>
#include <vector>

TEST(UmbrellaSuite, VectorOps) {
    std::vector<int> v = {1, 2, 3};
    ASSERT_EQ(v.size(), 3u);
    EXPECT_EQ(v.back(), 3);
}
