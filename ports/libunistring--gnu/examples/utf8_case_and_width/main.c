#include <unistr.h>
#include <unicase.h>
#include <uniwidth.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    const uint8_t *s = (const uint8_t *)"hello gcpkg";
    size_t len = u8_strlen(s);
    size_t out_len = 0;
    uint8_t *up = u8_toupper(s, len, NULL, NULL, NULL, &out_len);
    int w = u8_width(s, len, "UTF-8");
    printf("libunistring len=%zu width=%d upper=%.*s\n", len, w, (int)out_len, (char *)up);
    int ok = (up && out_len == len && up[0] == 'H');
    free(up);
    return ok ? 0 : 1;
}
