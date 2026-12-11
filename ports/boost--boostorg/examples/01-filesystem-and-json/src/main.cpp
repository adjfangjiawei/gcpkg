#include <boost/json.hpp>
#include <boost/smart_ptr/make_shared.hpp>
#include <cassert>
#include <iostream>

int main() {
    boost::json::value jv = boost::json::parse(R"({"tool":"gcpkg","ok":true})");
    assert(jv.at("tool").as_string() == "gcpkg");
    auto sp = boost::make_shared<std::string>("modular-boost");
    std::cout << "Boost JSON+SmartPtr: " << boost::json::serialize(jv) << " tag=" << *sp << "\n";
    return 0;
}
