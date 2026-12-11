#define SOKOL_IMPL
#include <sokol_log.h>
#include <stdio.h>

int main(void) {
    slog_func("demo", 3, 0, "hello from sokol_log", __LINE__, __FILE__, NULL);
    printf("sokol-log ok\n");
    return 0;
}
