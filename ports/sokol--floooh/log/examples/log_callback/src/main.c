#define SOKOL_IMPL
#include <sokol_log.h>
#include <assert.h>
#include <stdio.h>

typedef void (*sokol_logger_fn)(const char *, uint32_t, uint32_t,
                                const char *, uint32_t, const char *, void *);

int main(void) {
    /* Assign sokol_log's default logger to the standard Sokol logger callback signature. */
    sokol_logger_fn logger = slog_func;
    assert(logger != NULL);
    logger("gcpkg", 3, 0, "info message via slog_func", __LINE__, __FILE__, NULL);
    logger("gcpkg", 2, 1, "warn message via slog_func", __LINE__, __FILE__, NULL);
    printf("sokol_log callback interface verified\n");
    return 0;
}
