#include <argon2.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    const char *msg = argon2_error_message(ARGON2_OK);
    assert(msg != NULL);
    printf("CMake shared libargon2: %s\n", msg);
    return 0;
}
