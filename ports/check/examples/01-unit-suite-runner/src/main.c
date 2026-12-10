#include <check.h>
#include <stdio.h>

START_TEST(test_math) {
    ck_assert_int_eq(6 * 7, 42);
    ck_assert_str_eq("gcpkg", "gcpkg");
}
END_TEST

int main(void) {
    Suite *s = suite_create("Core");
    TCase *tc = tcase_create("Math");
    tcase_add_test(tc, test_math);
    suite_add_tcase(s, tc);
    SRunner *sr = srunner_create(s);
    srunner_set_fork_status(sr, CK_NOFORK);
    srunner_run_all(sr, CK_NORMAL);
    int fails = srunner_ntests_failed(sr);
    srunner_free(sr);
    return fails == 0 ? 0 : 1;
}
