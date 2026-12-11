#include <stdio.h>
#include <stdlib.h>

int main(void) {
    FILE *f = fopen("sample.sh", "w");
    if (!f) return 1;
    fprintf(f, "#!/usr/bin/env bash\necho ok\n");
    fclose(f);
    int rc = system("file --mime-type sample.sh");
    remove("sample.sh");
    if (rc != 0) return 2;
    printf("file-cli identify OK\n");
    return 0;
}
