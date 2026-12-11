#include <assimp/Importer.hpp>
#include <assimp/version.h>
#include <iostream>

int main() {
    Assimp::Importer importer;
    std::string exts;
    importer.GetExtensionList(exts);
    std::cout << "assimp " << aiGetVersionMajor() << "." << aiGetVersionMinor()
              << "." << aiGetVersionPatch() << " ext_len=" << exts.size() << "\n";
    return exts.empty() ? 1 : 0;
}
