#include <libkmod.h>
#include <stdio.h>

int main(void) {
    struct kmod_ctx *ctx = kmod_new(NULL, NULL);
    if (!ctx) return 1;
    struct kmod_list *list = NULL, *itr = NULL;
    int count = 0;
    if (kmod_module_new_from_loaded(ctx, &list) >= 0) {
        kmod_list_foreach(itr, list) { ++count; }
        kmod_module_unref_list(list);
    }
    kmod_unref(ctx);
    printf("kmod context OK: loaded_modules=%d\n", count);
    return 0;
}
