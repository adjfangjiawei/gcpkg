#include <argon2.h>
#include <stdio.h>

int main(void) {
    printf("argon2[no-cli] status: %s\n", argon2_error_message(ARGON2_OK));
    return 0;
}
