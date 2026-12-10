#include <argon2.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    uint8_t pwd[] = "password";
    uint8_t salt[] = "saltysalt1234567";
    uint8_t ad[] = "associated-data";
    uint8_t out[32] = {0};
    argon2_context ctx = {
        .out = out, .outlen = sizeof(out),
        .pwd = pwd, .pwdlen = sizeof(pwd) - 1,
        .salt = salt, .saltlen = sizeof(salt) - 1,
        .secret = NULL, .secretlen = 0,
        .ad = ad, .adlen = sizeof(ad) - 1,
        .t_cost = 2, .m_cost = 1 << 12, .lanes = 2, .threads = 2,
        .version = ARGON2_VERSION_13,
        .allocate_cbk = NULL, .free_cbk = NULL,
        .flags = ARGON2_DEFAULT_FLAGS,
    };
    assert(argon2_ctx(&ctx, Argon2_id) == ARGON2_OK);
    printf("argon2_ctx (lanes=2, AD) first4=%02x%02x%02x%02x\n", out[0], out[1], out[2], out[3]);
    return 0;
}
