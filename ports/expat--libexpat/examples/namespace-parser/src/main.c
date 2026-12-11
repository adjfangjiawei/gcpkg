#include <expat.h>
#include <stdio.h>
#include <string.h>

static void XMLCALL on_start(void *ud, const XML_Char *name, const XML_Char **atts) {
    (void)atts;
    if (strstr(name, "http://example.com|node")) (*(int *)ud)++;
}

int main(void) {
    const char *xml = "<x:node xmlns:x='http://example.com'/>";
    XML_Parser p = XML_ParserCreateNS(NULL, '|');
    int matched = 0;
    XML_SetUserData(p, &matched);
    XML_SetElementHandler(p, on_start, NULL);
    if (XML_Parse(p, xml, (int)strlen(xml), 1) == XML_STATUS_ERROR) return 1;
    XML_ParserFree(p);
    if (matched != 1) return 2;
    printf("expat namespace OK: matched=%d\n", matched);
    return 0;
}
