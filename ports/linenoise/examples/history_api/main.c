#include <linenoise.h>
#include <linenoise.c>
#include <stdio.h>

int main(void) {
    linenoiseHistorySetMaxLen(16);
    int ok1 = linenoiseHistoryAdd("help");
    int ok2 = linenoiseHistoryAdd("version");
    printf("linenoise history added: %d %d\n", ok1, ok2);
    return (ok1 == 1 && ok2 == 1) ? 0 : 1;
}
