#include <cassert>
#include <cereal/archives/xml.hpp>
#include <cereal/types/map.hpp>
#include <cereal/types/string.hpp>
#include <iostream>
#include <map>
#include <sstream>

int main() {
    std::map<std::string, int> m = {{"a", 1}, {"b", 2}};
    std::stringstream ss;
    { cereal::XMLOutputArchive oa(ss); oa(cereal::make_nvp("items", m)); }
    std::map<std::string, int> out;
    { cereal::XMLInputArchive ia(ss); ia(out); }
    assert(out["a"] == 1 && out["b"] == 2);
    std::cout << "cereal XML roundtrip OK (entries=" << out.size() << ")\n";
    return 0;
}
