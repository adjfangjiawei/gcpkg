#include <stdio.h>
#include <X11/Xauth.h>

int main(void) {
    char *fn = XauFileName();
    printf("libXau XauFileName=%s\n", fn ? fn : "(none)");
    return 0;
}
