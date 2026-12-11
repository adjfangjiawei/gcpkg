#define TINYGLTF_IMPLEMENTATION
#define STB_IMAGE_IMPLEMENTATION
#define STB_IMAGE_WRITE_IMPLEMENTATION
#include <tiny_gltf.h>
#include <cstdio>
#include <string>

int main() {
    const std::string gltf = R"({"asset":{"version":"2.0"}})";
    tinygltf::TinyGLTF loader;
    tinygltf::Model model;
    std::string err, warn;
    bool ok = loader.LoadASCIIFromString(&model, &err, &warn, gltf.c_str(),
                                         static_cast<unsigned int>(gltf.size()), "");
    std::printf("tinygltf ok=%d version=%s\n", ok ? 1 : 0, model.asset.version.c_str());
    return (ok && model.asset.version == "2.0") ? 0 : 1;
}
