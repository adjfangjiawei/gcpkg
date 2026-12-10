#include <stdio.h>
#include <stdlib.h>

int main(void) {
    const char *tools[] = {"gif2rgb", "gifbuild", "gifclrmp", "giffix", "giftext", "giftool"};
    for (int i = 0; i < 6; ++i) {
        char cmd[128];
        snprintf(cmd, sizeof(cmd), "command -v %s >/dev/null", tools[i]);
        if (system(cmd) != 0) return i + 1;
    }
    printf("giflib-tools OK: all 6 CLI utilities available\n");
    return 0;
}
