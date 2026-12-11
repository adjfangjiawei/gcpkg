#include <popt.h>
#include <stdio.h>

int main(void) {
    int count = 0;
    const char* name = "default";
    struct poptOption opts[] = {
        { "count", 'c', POPT_ARG_INT, &count, 0, "repeat count", "N" },
        { "name",  'n', POPT_ARG_STRING, &name, 0, "user name", "STR" },
        POPT_TABLEEND
    };
    const char* argv[] = { "demo", "--count=7", "--name=gcpkg", NULL };
    poptContext ctx = poptGetContext(NULL, 3, argv, opts, 0);
    while (poptGetNextOpt(ctx) >= 0) {}
    poptFreeContext(ctx);
    printf("popt name=%s count=%d ok\n", name, count);
    return (count == 7) ? 0 : 1;
}
