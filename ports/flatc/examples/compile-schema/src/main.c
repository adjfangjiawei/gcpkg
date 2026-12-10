#include <stdio.h>
#include <stdlib.h>

int main(void) {
    FILE *f = fopen("monster.fbs", "w");
    if (!f) return 1;
    fprintf(f, "namespace demo;\ntable Monster { name:string; hp:short = 100; }\nroot_type Monster;\n");
    fclose(f);
    int rc = system("flatc --cpp monster.fbs");
    FILE *hdr = fopen("monster_generated.h", "r");
    int has_hdr = (hdr != NULL);
    if (hdr) fclose(hdr);
    remove("monster.fbs");
    remove("monster_generated.h");
    if (rc != 0 || !has_hdr) return 2;
    printf("flatc schema compilation OK: generated monster_generated.h\n");
    return 0;
}
