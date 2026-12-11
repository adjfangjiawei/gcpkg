#include <tree_sitter/api.h>
#include <stdio.h>

int main(void) {
    TSParser* p = ts_parser_new();
    if (!p) return 1;
    printf("tree-sitter abi=%u parser=%p\n", TREE_SITTER_LANGUAGE_VERSION, (void*)p);
    ts_parser_delete(p);
    return 0;
}
