#include <flatbuffers/flexbuffers.h>
#include <iostream>

int main() {
    flexbuffers::Builder fbb;
    fbb.Map([&]() {
        fbb.String("name", "gcpkg");
        fbb.Int("version", 24);
        fbb.Vector("tags", [&]() {
            fbb.String("atomic");
            fbb.String("fast");
        });
    });
    fbb.Finish();
    auto root = flexbuffers::GetRoot(fbb.GetBuffer()).AsMap();
    if (root["name"].AsString().str() != "gcpkg" || root["version"].AsInt32() != 24) return 1;
    if (root["tags"].AsVector().size() != 2) return 2;
    std::cout << "libflatbuffers FlexBuffers OK: name=" << root["name"].AsString().c_str()
              << " size=" << fbb.GetSize() << "\n";
    return 0;
}
