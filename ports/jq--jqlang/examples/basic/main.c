#include <stdio.h>
#include <jq.h>

int main(void) {
    jq_state *jq = jq_init();
    if (!jq) return 1;
    if (!jq_compile(jq, ".a + .b")) {
        jq_teardown(&jq);
        return 1;
    }
    jv input = jv_parse("{\"a\": 19, \"b\": 23}");
    jq_start(jq, input, 0);
    jv out = jq_next(jq);
    printf("jq result=%.0f\n", jv_number_value(out));
    jv_free(out);
    jq_teardown(&jq);
    return 0;
}
