#include <cassert>
#include <cstdint>
#include <iostream>
#include <string>
#include <google/protobuf/arena.h>
#include <google/protobuf/io/coded_stream.h>
#include <google/protobuf/io/zero_copy_stream_impl_lite.h>

int main() {
    google::protobuf::Arena arena;
    auto *s = google::protobuf::Arena::Create<std::string>(&arena, "gcpkg-protobuf-lite");
    assert(*s == "gcpkg-protobuf-lite");

    std::string wire;
    {
        google::protobuf::io::StringOutputStream sos(&wire);
        google::protobuf::io::CodedOutputStream cos(&sos);
        cos.WriteVarint32(29003u);
        cos.WriteVarint64(1234567890123ULL);
    }

    uint32_t v32 = 0;
    uint64_t v64 = 0;
    {
        google::protobuf::io::ArrayInputStream ais(wire.data(), static_cast<int>(wire.size()));
        google::protobuf::io::CodedInputStream cis(&ais);
        assert(cis.ReadVarint32(&v32));
        assert(cis.ReadVarint64(&v64));
    }
    assert(v32 == 29003u && v64 == 1234567890123ULL);
    std::cout << "protobuf-lite OK arena_bytes=" << arena.SpaceAllocated()
              << " v32=" << v32 << " v64=" << v64 << "\n";
    return 0;
}
