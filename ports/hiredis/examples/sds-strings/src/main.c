#include <hiredis/sds.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    sds s = sdsnew("gcpkg");
    s = sdscat(s, "-hiredis");
    int ok = (sdslen(s) == 13 && strcmp(s, "gcpkg-hiredis") == 0);
    printf("hiredis SDS OK: %s (len=%zu)\n", s, sdslen(s));
    sdsfree(s);
    return ok ? 0 : 1;
}
