#include <pcre.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *err = NULL;
    int erroff = 0;
    pcre *re = pcre_compile("([a-z]+)-([0-9]+)", 0, &err, &erroff, NULL);
    if (!re) return 1;
    int ovec[12];
    const char *s = "gcpkg-845";
    int rc = pcre_exec(re, NULL, s, (int)strlen(s), 0, 0, ovec, 12);
    printf("pcre %s rc=%d\n", pcre_version(), rc);
    pcre_free(re);
    return rc == 3 ? 0 : 2;
}
