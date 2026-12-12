#include <cassert>
#include <iostream>
#include <string>
#include <google/protobuf/compiler/parser.h>
#include <google/protobuf/descriptor.pb.h>
#include <google/protobuf/io/tokenizer.h>
#include <google/protobuf/io/zero_copy_stream_impl_lite.h>

namespace {
class SilentErrorCollector : public google::protobuf::io::ErrorCollector {
  public:
    void RecordError(int, google::protobuf::io::ColumnNumber, absl::string_view) override { ++errors; }
    int errors = 0;
};
}  // namespace

int main() {
    const std::string proto_src =
        "syntax = \"proto3\";\n"
        "package demo;\n"
        "message Point { int32 x = 1; int32 y = 2; }\n";
    google::protobuf::io::ArrayInputStream ais(proto_src.data(), static_cast<int>(proto_src.size()));
    SilentErrorCollector ec;
    google::protobuf::io::Tokenizer tok(&ais, &ec);
    google::protobuf::compiler::Parser parser;
    google::protobuf::FileDescriptorProto fdp;
    assert(parser.Parse(&tok, &fdp));
    assert(ec.errors == 0);
    assert(fdp.message_type_size() == 1);
    assert(fdp.message_type(0).name() == "Point");
    std::cout << "protobuf-protoc OK parsed_message=" << fdp.message_type(0).name()
              << " fields=" << fdp.message_type(0).field_size() << "\n";
    return 0;
}
