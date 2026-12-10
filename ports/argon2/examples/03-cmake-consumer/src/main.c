#include <argon2.h>
#include <stdio.h>

int main(void) {
    printf("CMake argon2 umbrella: %s\n", argon2_type2string(Argon2_id, 1));
    return 0;
}
