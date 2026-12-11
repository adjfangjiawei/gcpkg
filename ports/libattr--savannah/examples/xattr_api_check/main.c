#include <attr/attributes.h>
#include <stdio.h>

int main(void) {
    char buf[64];
    int len = sizeof(buf);
    int rc = attr_get("/nonexistent_gcpkg_path", "user.test", buf, &len, 0);
    printf("attr_get nonexistent rc=%d (expected -1)\n", rc);
    return rc == -1 ? 0 : 1;
}
