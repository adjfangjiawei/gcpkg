#include <assert.h>
#include <brotli/shared_dictionary.h>
#include <brotli/types.h>
#include <stdio.h>
int main(void) {
    const BrotliDictionary *dict = BrotliGetDictionary();
    assert(dict != NULL && dict->size_bits_by_length[4] > 0);
    printf("brotli-common built-in dictionary loaded OK\n");
    return 0;
}
