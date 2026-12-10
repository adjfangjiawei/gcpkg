#include <stdio.h>
#include <stdlib.h>

int main(void) {
    /* Verify bdftruncate and ucs2any binaries are on PATH */
    int r1 = system("command -v bdftruncate >/dev/null");
    int r2 = system("command -v ucs2any >/dev/null");
    if (r1 != 0 || r2 != 0) return 1;
    printf("fontutil CLI tools OK: bdftruncate + ucs2any available\n");
    return 0;
}
