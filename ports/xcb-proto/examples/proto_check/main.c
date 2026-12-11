#include <stdio.h>
#include <stdlib.h>

int main(void) {
    const char *pc = getenv("PKG_CONFIG_PATH");
    printf("xcb-proto data port ready (PKG_CONFIG_PATH=%s)\n", pc ? pc : "(unset)");
    return 0;
}
