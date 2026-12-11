#include <tinyxml2.h>
#include <cstdio>

int main() {
    tinyxml2::XMLDocument doc;
    if (doc.Parse("<pkg name='gcpkg' version='1'/>") != tinyxml2::XML_SUCCESS) return 1;
    auto* el = doc.FirstChildElement("pkg");
    if (!el) return 1;
    std::printf("tinyxml2 name=%s version=%d\n", el->Attribute("name"), el->IntAttribute("version"));
    return el->IntAttribute("version") == 1 ? 0 : 1;
}
