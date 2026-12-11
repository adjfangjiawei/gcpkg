#include <cbor.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    cbor_item_t *root = cbor_new_definite_map(2);
    cbor_map_add(root, (struct cbor_pair){
        .key = cbor_move(cbor_build_string("pkg")),
        .value = cbor_move(cbor_build_string("gcpkg"))
    });
    cbor_map_add(root, (struct cbor_pair){
        .key = cbor_move(cbor_build_string("ver")),
        .value = cbor_move(cbor_build_uint16(2026))
    });
    unsigned char *buf = NULL;
    size_t sz = 0;
    size_t len = cbor_serialize_alloc(root, &buf, &sz);
    struct cbor_load_result res;
    cbor_item_t *dec = cbor_load(buf, len, &res);
    size_t map_sz = dec ? cbor_map_size(dec) : 0;
    printf("cbor bytes=%zu decoded_entries=%zu\n", len, map_sz);
    if (dec) cbor_decref(&dec);
    free(buf);
    cbor_decref(&root);
    return (len > 0 && map_sz == 2) ? 0 : 1;
}
