#include <setjmp.h>
#include <stdarg.h>
#include <stddef.h>
#include <stdint.h>
#include <cmocka.h>

static void test_addition(void **state) {
    (void)state;
    assert_int_equal(20 + 22, 42);
    assert_string_equal("cmocka", "cmocka");
}
int main(void) {
    const struct CMUnitTest tests[] = { cmocka_unit_test(test_addition) };
    return cmocka_run_group_tests(tests, NULL, NULL);
}
