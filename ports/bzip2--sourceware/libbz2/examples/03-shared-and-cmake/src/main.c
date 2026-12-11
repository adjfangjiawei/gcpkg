#include <bzlib.h>
#include <stdio.h>
int main(void) { printf("CMake shared libbz2=%s\n", BZ2_bzlibVersion()); return 0; }
