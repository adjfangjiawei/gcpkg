#include <stdio.h>

int main(void) {
#ifdef __clang_version__
    printf("compiled with clang %s\n", __clang_version__);
#else
    printf("compiled without clang version macro\n");
#endif
    return 0;
}
