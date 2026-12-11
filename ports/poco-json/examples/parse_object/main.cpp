#include <Poco/JSON/Parser.h>
#include <Poco/JSON/Object.h>
#include <iostream>

int main() {
    Poco::JSON::Parser parser;
    auto res = parser.parse(R"({"name":"gcpkg","count":42})");
    auto obj = res.extract<Poco::JSON::Object::Ptr>();
    std::string name = obj->getValue<std::string>("name");
    int count = obj->getValue<int>("count");
    std::cout << "poco-json name=" << name << " count=" << count << "\n";
    return (name == "gcpkg" && count == 42) ? 0 : 1;
}
