#include <unity/unity.h>

void setUp(void) {}
void tearDown(void) {}

static void test_mul(void) {
    TEST_ASSERT_EQUAL_INT(36, 6 * 6);
}

int main(void) {
    UNITY_BEGIN();
    RUN_TEST(test_mul);
    return UNITY_END();
}
