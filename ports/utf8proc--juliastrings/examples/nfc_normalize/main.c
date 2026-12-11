#include <utf8proc.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    utf8proc_uint8_t* norm = utf8proc_NFC((const utf8proc_uint8_t*)"gcpkg");
    if (!norm) return 1;
    printf("utf8proc version=%s nfc=%s\n", utf8proc_version(), (const char*)norm);
    free(norm);
    return 0;
}
