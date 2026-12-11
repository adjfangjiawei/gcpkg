#include <capstone/capstone.h>
#include <stdio.h>
int main(void) {
    int maj = 0, min = 0;
    cs_version(&maj, &min);
    printf("CMake capstone %d.%d\n", maj, min);
    return 0;
}
