#include <lexbor/html/parser.h>
#include <lexbor/dom/interfaces/element.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *html = "<html><head><title>GCPKG Test</title></head><body><p id='msg'>Hello</p></body></html>";
    lxb_html_document_t *doc = lxb_html_document_create();
    if (!doc) return 1;
    if (lxb_html_document_parse(doc, (const lxb_char_t *)html, strlen(html)) != LXB_STATUS_OK) return 2;
    size_t len = 0;
    const lxb_char_t *title = lxb_html_document_title(doc, &len);
    printf("title=%.*s\n", (int)len, (const char *)title);
    lxb_html_document_destroy(doc);
    return (len == 10 && memcmp(title, "GCPKG Test", 10) == 0) ? 0 : 3;
}
