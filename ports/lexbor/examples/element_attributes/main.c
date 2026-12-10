#include <lexbor/html/parser.h>
#include <lexbor/dom/interfaces/element.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *html = "<a href='https://example.org' data-id='42'>Link</a>";
    lxb_html_document_t *doc = lxb_html_document_create();
    if (!doc) return 1;
    if (lxb_html_document_parse(doc, (const lxb_char_t *)html, strlen(html)) != LXB_STATUS_OK) return 2;
    lxb_dom_collection_t *col = lxb_dom_collection_make(&doc->dom_document, 4);
    lxb_dom_elements_by_tag_name(lxb_dom_interface_element(doc->body), col, (const lxb_char_t *)"a", 1);
    size_t n = lxb_dom_collection_length(col);
    printf("found %zu <a> elements\n", n);
    lxb_dom_collection_destroy(col, true);
    lxb_html_document_destroy(doc);
    return n == 1 ? 0 : 3;
}
