#include <gtest/gtest.h>

TEST(AutoMain, WorksWithoutMain) {
    EXPECT_STREQ("gcpkg", "gcpkg");
    EXPECT_NEAR(3.14159, 3.1416, 1e-3);
}
