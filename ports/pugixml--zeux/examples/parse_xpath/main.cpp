#include <pugixml.hpp>
#include <iostream>

int main() {
    pugi::xml_document doc;
    auto res = doc.load_string("<pkgs><pkg name='pugixml' ver='1.14'/></pkgs>");
    if (!res) return 1;
    auto node = doc.select_node("/pkgs/pkg[@name='pugixml']").node();
    std::string ver = node.attribute("ver").as_string();
    std::cout << "pugixml ver=" << ver << "\n";
    return (ver == "1.14") ? 0 : 2;
}
