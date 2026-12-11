#define NK_IMPLEMENTATION
#define NK_INCLUDE_FIXED_TYPES
#define NK_INCLUDE_STANDARD_IO
#define NK_INCLUDE_DEFAULT_ALLOCATOR
#include <nuklear.h>
#include <stdio.h>

int main(void) {
    struct nk_context ctx;
    struct nk_user_font font = {0};
    font.height = 12.0f;
    int ok = nk_init_default(&ctx, &font);
    printf("nuklear nk_init_default=%d\n", ok);
    nk_free(&ctx);
    return ok ? 0 : 1;
}
