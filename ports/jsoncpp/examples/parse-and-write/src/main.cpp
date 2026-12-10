#include <json/json.h>
#include <iostream>
#include <sstream>

int main() {
    Json::Value root;
    root["name"] = "gcpkg";
    root["items"].append(10);
    root["items"].append(20);
    Json::StreamWriterBuilder wb;
    wb["indentation"] = "";
    std::string s = Json::writeString(wb, root);

    Json::Value parsed;
    Json::CharReaderBuilder rb;
    std::string errs;
    std::istringstream is(s);
    if (!Json::parseFromStream(rb, is, &parsed, &errs)) return 1;
    if (parsed["name"].asString() != "gcpkg" || parsed["items"][1].asInt() != 20) return 2;
    std::cout << "jsoncpp OK: " << s << "\n";
    return 0;
}
