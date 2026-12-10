#include <draco/compression/decode.h>
#include <draco/compression/encode.h>
#include <draco/mesh/triangle_soup_mesh_builder.h>
#include <iostream>

int main() {
    draco::TriangleSoupMeshBuilder mb;
    mb.Start(1);
    int pos_att = mb.AddAttribute(draco::GeometryAttribute::POSITION, 3, draco::DT_FLOAT32);
    float p0[3] = {0.f, 0.f, 0.f};
    float p1[3] = {1.f, 0.f, 0.f};
    float p2[3] = {0.f, 1.f, 0.f};
    mb.SetAttributeValuesForFace(pos_att, draco::FaceIndex(0), p0, p1, p2);
    auto mesh = mb.Finalize();
    if (!mesh) return 1;

    draco::Encoder encoder;
    encoder.SetAttributeQuantization(draco::GeometryAttribute::POSITION, 11);
    draco::EncoderBuffer enc_buf;
    auto st = encoder.EncodeMeshToBuffer(*mesh, &enc_buf);
    if (!st.ok()) return 2;

    draco::DecoderBuffer dec_buf;
    dec_buf.Init(enc_buf.data(), enc_buf.size());
    draco::Decoder decoder;
    auto dec = decoder.DecodeMeshFromBuffer(&dec_buf);
    if (!dec.ok() || dec.value()->num_faces() != 1) return 3;

    std::cout << "libdraco mesh roundtrip OK: " << enc_buf.size()
              << " bytes, faces=" << dec.value()->num_faces() << "\n";
    return 0;
}
