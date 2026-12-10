#include <CUnit/Basic.h>
static void t1(void) { CU_ASSERT(1 == 1); }
int main(void) {
    CU_initialize_registry();
    CU_add_test(CU_add_suite("CM", NULL, NULL), "t1", t1);
    CU_basic_run_tests();
    unsigned f = CU_get_number_of_failures();
    CU_cleanup_registry();
    return f ? 1 : 0;
}
