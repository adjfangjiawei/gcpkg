#include <check.h>
START_TEST(t_ok) { ck_assert(1 == 1); } END_TEST
int main(void) {
    Suite *s = suite_create("CM"); TCase *tc = tcase_create("C");
    tcase_add_test(tc, t_ok); suite_add_tcase(s, tc);
    SRunner *sr = srunner_create(s); srunner_set_fork_status(sr, CK_NOFORK);
    srunner_run_all(sr, CK_MINIMAL); int f = srunner_ntests_failed(sr); srunner_free(sr);
    return f ? 1 : 0;
}
