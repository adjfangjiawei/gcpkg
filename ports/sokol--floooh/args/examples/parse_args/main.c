#define SOKOL_IMPL
#include <sokol_args.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char* argv[] = {"demo", "mode=fast", "count=3"};
    sargs_desc d = {0};
    d.argc = 3;
    d.argv = argv;
    sargs_setup(&d);
    const char* mode = sargs_value("mode");
    int ok = strcmp(mode, "fast") == 0;
    printf("sokol-args mode=%s\n", mode);
    sargs_shutdown();
    return ok ? 0 : 1;
}
