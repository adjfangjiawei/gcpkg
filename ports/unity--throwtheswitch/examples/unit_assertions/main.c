#include <unity/unity.h>

void setUp(void) {}
void tearDown(void) {}

static void test_add(void) {
    TEST_ASSERT_EQUAL_INT(42, 20 + 22);
}

int main(void) {
    UNITY_BEGIN();
    RUN_TEST(test_add);
    return UNITY_END();
}
