#include <inja/inja.hpp>
#include <iostream>

int main() {
    inja::json data;
    data["tool"] = "gcpkg";
    data["items"] = {"a", "b", "c"};
    std::string out = inja::render("{{ tool }}:{% for x in items %}{{ x }}{% endfor %}", data);
    if (out != "gcpkg:abc") return 1;
    std::cout << "inja render OK: " << out << "\n";
    return 0;
}
