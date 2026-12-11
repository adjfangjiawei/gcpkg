#include <draco/compression/encode.h>
#include <draco/mesh/triangle_soup_mesh_builder.h>
#include <cstdlib>
#include <iostream>

int main() {
    draco::TriangleSoupMeshBuilder mb;
    mb.Start(1);
    int pos = mb.AddAttribute(draco::GeometryAttribute::POSITION, 3, draco::DT_FLOAT32);
    float a[3]={0,0,0}, b[3]={1,0,0}, c[3]={0,1,0};
    mb.SetAttributeValuesForFace(pos, draco::FaceIndex(0), a, b, c);
    auto mesh = mb.Finalize();
    draco::Encoder enc;
    draco::EncoderBuffer buf;
    if (!enc.EncodeMeshToBuffer(*mesh, &buf).ok()) return 1;
    int rc = std::system("draco_encoder -h >/dev/null 2>&1");
    (void)rc;
    std::cout << "draco umbrella OK: encoded=" << buf.size() << " bytes\n";
    return 0;
}
