#include <idna.h>
#include <idn-free.h>
#include <stringprep.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char *ascii = NULL;
    int rc = idna_to_ascii_8z("m\xc3\xbcnchen.example", &ascii, 0);
    if (rc != IDNA_SUCCESS || !ascii) return 1;
    printf("libidn %s ascii=%s\n", stringprep_check_version(NULL), ascii);
    int ok = (strcmp(ascii, "xn--mnchen-3ya.example") == 0);
    idn_free(ascii);
    return ok ? 0 : 2;
}
