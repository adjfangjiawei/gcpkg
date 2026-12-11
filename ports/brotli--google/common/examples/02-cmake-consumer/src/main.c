#include <brotli/shared_dictionary.h>
#include <stdio.h>
int main(void) {
    printf("CMake brotli-common dict=%p\n", (const void *)BrotliGetDictionary());
    return 0;
}
