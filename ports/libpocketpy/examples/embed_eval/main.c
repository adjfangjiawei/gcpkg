#include <pocketpy.h>
#include <stdio.h>

int main(void) {
    py_initialize();
    bool ok = py_exec("x = sum([1, 2, 3, 4, 5])", "main.py", EXEC_MODE, NULL);
    if (!ok) { py_printexc(); py_finalize(); return 1; }
    ok = py_eval("x", NULL);
    if (!ok) { py_printexc(); py_finalize(); return 2; }
    py_i64 val = py_toint(py_retval());
    py_finalize();
    printf("libpocketpy sum=%lld ok\n", (long long)val);
    return (val == 15) ? 0 : 3;
}
