#include <argon2.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *pwd = "secret-key";
    const uint8_t salt[16] = "0123456789abcdef";
    uint8_t hash_i[32], hash_d[32];
    assert(argon2i_hash_raw(2, 1 << 12, 1, pwd, strlen(pwd), salt, sizeof(salt), hash_i, sizeof(hash_i)) == ARGON2_OK);
    assert(argon2d_hash_raw(2, 1 << 12, 1, pwd, strlen(pwd), salt, sizeof(salt), hash_d, sizeof(hash_d)) == ARGON2_OK);
    assert(memcmp(hash_i, hash_d, sizeof(hash_i)) != 0);
    printf("Argon2i[0..3]=%02x%02x%02x%02x Argon2d[0..3]=%02x%02x%02x%02x\n",
           hash_i[0], hash_i[1], hash_i[2], hash_i[3], hash_d[0], hash_d[1], hash_d[2], hash_d[3]);
    return 0;
}
