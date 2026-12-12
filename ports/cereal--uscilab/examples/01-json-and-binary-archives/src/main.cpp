#include <cassert>
#include <cereal/archives/binary.hpp>
#include <cereal/archives/json.hpp>
#include <cereal/types/string.hpp>
#include <cereal/types/vector.hpp>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

struct Record {
    int id;
    std::string name;
    std::vector<int> scores;
    template <class Archive> void serialize(Archive &ar) {
        ar(CEREAL_NVP(id), CEREAL_NVP(name), CEREAL_NVP(scores));
    }
};

int main() {
    Record src{1, "gcpkg", {10, 20, 30}};
    std::stringstream ss;
    { cereal::JSONOutputArchive oa(ss); oa(CEREAL_NVP(src)); }
    Record dst{};
    { cereal::JSONInputArchive ia(ss); ia(dst); }
    assert(dst.id == 1 && dst.name == "gcpkg" && dst.scores.size() == 3);

    std::stringstream bs;
    { cereal::BinaryOutputArchive boa(bs); boa(src); }
    Record dst2{};
    { cereal::BinaryInputArchive bia(bs); bia(dst2); }
    assert(dst2.name == "gcpkg" && dst2.scores[2] == 30);
    std::cout << "cereal JSON+Binary roundtrip verified (" << dst2.scores.size() << " scores)\n";
    return 0;
}
