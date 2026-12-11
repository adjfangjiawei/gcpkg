#include <tommath.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    mp_int base, exp, mod, res;
    if (mp_init_multi(&base, &exp, &mod, &res, NULL) != MP_OKAY) return 1;
    mp_set_u32(&base, 2);
    mp_set_u32(&exp, 16);
    mp_set_u32(&mod, 1000);
    mp_exptmod(&base, &exp, &mod, &res);
    char buf[64];
    mp_to_decimal(&res, buf, sizeof(buf));
    printf("2^16 mod 1000 = %s\n", buf);
    int ok = strcmp(buf, "536") == 0;
    mp_clear_multi(&base, &exp, &mod, &res, NULL);
    return ok ? 0 : 2;
}
