#include <expat.h>
#include <stdio.h>
#include <string.h>

typedef struct { int elems; } State;
static void XMLCALL on_start(void *ud, const XML_Char *name, const XML_Char **atts) {
    (void)name; (void)atts;
    ((State *)ud)->elems++;
}

int main(void) {
    const char *xml = "<root><item id='1'>alpha</item><item id='2'>beta</item></root>";
    XML_Parser p = XML_ParserCreate(NULL);
    State st = {0};
    XML_SetUserData(p, &st);
    XML_SetElementHandler(p, on_start, NULL);
    if (XML_Parse(p, xml, (int)strlen(xml), 1) == XML_STATUS_ERROR) return 1;
    XML_ParserFree(p);
    if (st.elems != 3) return 2;
    printf("expat SAX OK: version=%s elements=%d\n", XML_ExpatVersion(), st.elems);
    return 0;
}
