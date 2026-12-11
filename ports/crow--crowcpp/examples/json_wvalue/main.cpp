#include <crow/json.h>
#include <iostream>

int main() {
    crow::json::wvalue x;
    x["tool"] = "gcpkg";
    x["ok"] = true;
    std::string s = x.dump();
    std::cout << "crow " << s << "\n";
    return (s.find("gcpkg") != std::string::npos) ? 0 : 1;
}
