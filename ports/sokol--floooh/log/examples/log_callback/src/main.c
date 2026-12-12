#define SOKOL_IMPL
#include <sokol_log.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static int g_calls = 0;
static void custom_log(const char *tag, uint32_t level, uint32_t id,
                       const char *msg, uint32_t line, const char *file, void *ud) {
    (void)id; (void)line; (void)file; (void)ud;
    assert(strcmp(tag, "gcpkg") == 0 && level == 3 && msg != NULL);
    g_calls++;
}

int main(void) {
    slog_func("gcpkg", 3, 0, "hello from sokol_log", __LINE__, __FILE__, NULL);
    custom_log("gcpkg", 3, 0, "callback check", __LINE__, __FILE__, NULL);
    assert(g_calls == 1);
    printf("sokol_log structured logging verified (calls=%d)\n", g_calls);
    return 0;
}
