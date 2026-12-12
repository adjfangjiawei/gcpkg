#define SOKOL_IMPL
#include <sokol_args.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char *argv[] = { "demo", "mode=fast", "jobs=8", "verbose=true" };
    sargs_desc d = { 0 };
    d.argc = 4;
    d.argv = argv;
    sargs_setup(&d);
    assert(sargs_isvalid());
    assert(sargs_exists("mode") && strcmp(sargs_value("mode"), "fast") == 0);
    assert(strcmp(sargs_value_def("missing", "fallback"), "fallback") == 0);
    assert(sargs_boolean("verbose"));
    assert(sargs_num_args() == 3);
    printf("sokol_args parsed %d args: mode=%s jobs=%s\n",
           sargs_num_args(), sargs_value("mode"), sargs_value("jobs"));
    sargs_shutdown();
    return 0;
}
