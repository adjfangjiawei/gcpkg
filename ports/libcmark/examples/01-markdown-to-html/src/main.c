#include <assert.h>
#include <cmark.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(void) {
    const char *md = "# Hello **gcpkg**\n\n- item 1\n- item 2\n";
    char *html = cmark_markdown_to_html(md, strlen(md), CMARK_OPT_DEFAULT);
    assert(strstr(html, "<strong>gcpkg</strong>") != NULL);
    printf("libcmark HTML:\n%s", html);
    free(html);
    return 0;
}
