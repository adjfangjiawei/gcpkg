#include <argon2.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *pwd = "correct-horse-battery-staple";
    const uint8_t salt[16] = "somesalt12345678";
    char encoded[128];
    int rc = argon2id_hash_encoded(2, 1 << 12, 1, pwd, strlen(pwd), salt, sizeof(salt), 32, encoded, sizeof(encoded));
    assert(rc == ARGON2_OK);
    assert(argon2id_verify(encoded, pwd, strlen(pwd)) == ARGON2_OK);
    assert(argon2id_verify(encoded, "wrong", 5) == ARGON2_VERIFY_MISMATCH);
    printf("Argon2id verified: %s\n", encoded);
    return 0;
}
