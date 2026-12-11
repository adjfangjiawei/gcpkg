#include <stdio.h>
#include <sys/acl.h>

int main(void) {
    acl_t acl = acl_init(4);
    if (!acl) {
        fprintf(stderr, "acl_init failed\n");
        return 1;
    }
    printf("libacl acl_init ok\n");
    acl_free(acl);
    return 0;
}
