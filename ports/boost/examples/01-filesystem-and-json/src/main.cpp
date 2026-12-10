#include <boost/filesystem.hpp>
#include <boost/json.hpp>
#include <cassert>
#include <iostream>

int main() {
    boost::json::value jv = boost::json::parse(R"({"tool":"gcpkg","ok":true})");
    assert(jv.at("tool").as_string() == "gcpkg");
    auto p = boost::filesystem::path("/tmp") / "demo.txt";
    std::cout << "Boost JSON+FS: " << boost::json::serialize(jv) << " path=" << p.string() << "\n";
    return 0;
}
