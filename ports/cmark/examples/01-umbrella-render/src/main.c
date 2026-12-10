#include <cmark.h>
#include <stdio.h>
#include <stdlib.h>
int main(void) {
    char *h = cmark_markdown_to_html("**ok**", 6, CMARK_OPT_DEFAULT);
    printf("cmark umbrella: %s", h);
    free(h);
    return 0;
}
