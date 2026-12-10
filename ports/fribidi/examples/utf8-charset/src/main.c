#include <fribidi.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *utf8 = "Hello";
    FriBidiChar ucs4[16] = {0};
    FriBidiStrIndex n = fribidi_charset_to_unicode(FRIBIDI_CHAR_SET_UTF8, utf8, (FriBidiStrIndex)strlen(utf8), ucs4);
    char back[16] = {0};
    fribidi_unicode_to_charset(FRIBIDI_CHAR_SET_UTF8, ucs4, n, back);
    if (strcmp(back, utf8) != 0) return 1;
    printf("fribidi UTF-8 roundtrip OK: %s (%d chars)\n", back, (int)n);
    return 0;
}
