#include <CUnit/Basic.h>
static void test_add(void) { CU_ASSERT_EQUAL(19 + 23, 42); }
int main(void) {
    if (CU_initialize_registry() != CUE_SUCCESS) return 1;
    CU_pSuite s = CU_add_suite("Suite", NULL, NULL);
    CU_add_test(s, "add", test_add);
    CU_basic_set_mode(CU_BRM_VERBOSE);
    CU_basic_run_tests();
    unsigned int fails = CU_get_number_of_failures();
    CU_cleanup_registry();
    return fails == 0 ? 0 : 1;
}
