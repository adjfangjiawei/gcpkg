#include <tiny_obj_loader.h>
#include <cstdio>
#include <string>

int main() {
    const std::string obj = "v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n";
    tinyobj::ObjReader reader;
    bool ok = reader.ParseFromString(obj, "");
    size_t verts = reader.GetAttrib().vertices.size() / 3;
    std::printf("tinyobjloader ok=%d verts=%zu\n", ok ? 1 : 0, verts);
    return (ok && verts == 3) ? 0 : 1;
}
