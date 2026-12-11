#include <linebreak.h>
#include <wordbreak.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    init_linebreak();
    init_wordbreak();
    const char *s = "Hello world!";
    size_t n = strlen(s);
    char lbrks[32], wbrks[32];
    set_linebreaks_utf8((const utf8_t *)s, n, "en", lbrks);
    set_wordbreaks_utf8((const utf8_t *)s, n, "en", wbrks);
    printf("libunibreak 0x%x space_lbrk=%d\n", unibreak_version, (int)lbrks[5]);
    return lbrks[5] == LINEBREAK_ALLOWBREAK ? 0 : 1;
}
