#include <libpkgconf/libpkgconf.h>
#include <stdio.h>

int main(void) {
    int cmp = pkgconf_compare_version("2.3.0", "2.2.0");
    printf("pkgconf umbrella version_cmp=%d\n", cmp);
    return cmp > 0 ? 0 : 1;
}
