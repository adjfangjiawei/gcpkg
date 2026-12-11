#include <mxml.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    mxml_node_t *xml = mxmlNewXML("1.0");
    mxml_node_t *node = mxmlNewElement(xml, "pkg");
    mxmlElementSetAttr(node, "name", "gcpkg");
    mxmlNewText(node, 0, "ok");
    char buf[256];
    mxmlSaveString(xml, NULL, buf, sizeof(buf));
    printf("mxml: %s\n", buf);
    int ok = strstr(buf, "gcpkg") != NULL;
    mxmlDelete(xml);
    return ok ? 0 : 1;
}
