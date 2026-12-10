#include <jsoncons/json.hpp>
#include <jsoncons_ext/jsonpath/jsonpath.hpp>
#include <iostream>

int main() {
    auto doc = jsoncons::json::parse(R"({"pkgs":[{"name":"a","v":1},{"name":"b","v":2}]})");
    auto res = jsoncons::jsonpath::json_query(doc, "$.pkgs[?(@.v > 1)].name");
    if (res.size() != 1 || res[0].as<std::string>() != "b") return 1;
    std::cout << "jsoncons JSONPath OK: " << res << "\n";
    return 0;
}
