#define NK_IMPLEMENTATION
#ifndef NK_INCLUDE_FIXED_TYPES
#define NK_INCLUDE_FIXED_TYPES
#endif
#ifndef NK_INCLUDE_DEFAULT_ALLOCATOR
#define NK_INCLUDE_DEFAULT_ALLOCATOR
#endif
#include <nuklear.h>
#include <assert.h>
#include <stdio.h>

static float dummy_width(nk_handle handle, float height, const char *text, int len) {
    (void)handle; (void)text;
    return (float)len * (height * 0.5f);
}

int main(void) {
    struct nk_context ctx;
    struct nk_user_font font = { 0 };
    font.height = 14.0f;
    font.width = dummy_width;

    assert(nk_init_default(&ctx, &font) == 1);
    if (nk_begin(&ctx, "gcpkg", nk_rect(10, 10, 220, 140), NK_WINDOW_BORDER | NK_WINDOW_TITLE)) {
        nk_layout_row_dynamic(&ctx, 24, 1);
        nk_label(&ctx, "Immediate-mode GUI active", NK_TEXT_LEFT);
    }
    nk_end(&ctx);

    /* Verify draw commands were emitted for the headless window. */
    int cmds = 0;
    const struct nk_command *cmd;
    nk_foreach(cmd, &ctx) { cmds++; }
    assert(cmds > 0);
    printf("nuklear headless frame OK: emitted %d draw commands\n", cmds);
    nk_clear(&ctx);
    nk_free(&ctx);
    return 0;
}
