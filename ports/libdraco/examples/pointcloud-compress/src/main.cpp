#include <draco/compression/decode.h>
#include <draco/compression/encode.h>
#include <draco/point_cloud/point_cloud_builder.h>
#include <iostream>

int main() {
    draco::PointCloudBuilder pcb;
    pcb.Start(4);
    int att = pcb.AddAttribute(draco::GeometryAttribute::POSITION, 3, draco::DT_FLOAT32);
    for (int i = 0; i < 4; ++i) {
        float pt[3] = {float(i), float(i * 2), float(i * 3)};
        pcb.SetAttributeValueForPoint(att, draco::PointIndex(i), pt);
    }
    auto pc = pcb.Finalize(false);
    if (!pc) return 1;

    draco::Encoder enc;
    draco::EncoderBuffer buf;
    if (!enc.EncodePointCloudToBuffer(*pc, &buf).ok()) return 2;

    draco::DecoderBuffer dbuf;
    dbuf.Init(buf.data(), buf.size());
    draco::Decoder dec;
    auto res = dec.DecodePointCloudFromBuffer(&dbuf);
    if (!res.ok() || res.value()->num_points() != 4) return 3;
    std::cout << "libdraco pointcloud OK: points=" << res.value()->num_points() << "\n";
    return 0;
}
