#include <nlohmann/json.hpp>
#include <cstdio>
#include <string>

int main() {
    auto j = nlohmann::json::parse(R"({"name":"gcpkg","nums":[1,2,3]})");
    int sum = 0;
    for (int v : j["nums"]) sum += v;
    std::printf("nlohmann-json name=%s sum=%d\n", j["name"].get<std::string>().c_str(), sum);
    return (j["name"] == "gcpkg" && sum == 6) ? 0 : 1;
}
