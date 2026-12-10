#include <json/json.h>
#include <iostream>
int main() {
    Json::Value v(42);
    std::cout << "jsoncpp CMake OK: " << v.asInt() << "\n";
    return 0;
}
