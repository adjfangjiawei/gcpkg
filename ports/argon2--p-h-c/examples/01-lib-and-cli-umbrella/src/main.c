#include <argon2.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char encoded[128];
    assert(argon2id_hash_encoded(1, 1 << 10, 1, "pw", 2, "saltsaltsalt1234", 16, 32, encoded, sizeof(encoded)) == ARGON2_OK);
    printf("argon2 umbrella encoded: %s\n", encoded);
    return 0;
}
