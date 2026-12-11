#include <pocketpy.h>
#include <stdio.h>

int main(void) {
    py_initialize();
    if (!py_eval("2 ** 10", NULL)) { py_printexc(); py_finalize(); return 1; }
    py_i64 v = py_toint(py_retval());
    py_finalize();
    printf("pocketpy umbrella 2**10=%lld ok\n", (long long)v);
    return (v == 1024) ? 0 : 2;
}
