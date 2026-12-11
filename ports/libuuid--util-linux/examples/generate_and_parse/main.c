#include <uuid/uuid.h>
#include <stdio.h>

int main(void) {
    uuid_t u1, u2;
    uuid_generate_random(u1);
    char str[37];
    uuid_unparse_lower(u1, str);
    int rc = uuid_parse(str, u2);
    printf("uuid=%s parse=%d cmp=%d\n", str, rc, uuid_compare(u1, u2));
    return (rc == 0 && uuid_compare(u1, u2) == 0) ? 0 : 1;
}
