#include <gmock/gmock.h>
#include <gtest/gtest.h>

struct Adder {
    virtual ~Adder() = default;
    virtual int add(int a, int b) = 0;
};

struct MockAdder : Adder {
    MOCK_METHOD(int, add, (int, int), (override));
};

TEST(GmockBasic, ExpectCall) {
    MockAdder m;
    EXPECT_CALL(m, add(2, 3)).WillOnce(::testing::Return(5));
    EXPECT_EQ(m.add(2, 3), 5);
}

int main(int argc, char** argv) {
    ::testing::InitGoogleMock(&argc, argv);
    return RUN_ALL_TESTS();
}
