#include <atasmart.h>
#include <stdio.h>

int main(void) {
    const char *good = sk_smart_overall_to_string(SK_SMART_OVERALL_GOOD);
    const char *unit = sk_smart_attribute_unit_to_string(SK_SMART_ATTRIBUTE_UNIT_MKELVIN);
    const char *st = sk_smart_self_test_to_string(SK_SMART_SELF_TEST_SHORT);
    printf("overall=%s unit=%s test=%s\n", good, unit, st);
    return (good && unit && st) ? 0 : 1;
}
