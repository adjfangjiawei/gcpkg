#include <gmp.h>
#include <stdio.h>

int main(void) {
    mpz_t f;
    mpz_init(f);
    mpz_fac_ui(f, 50);
    char buf[128];
    gmp_snprintf(buf, sizeof(buf), "%Zd", f);
    mpz_clear(f);
    printf("gmp 50! OK: %s\n", buf);
    return 0;
}
