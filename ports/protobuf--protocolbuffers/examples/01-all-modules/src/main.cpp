#include <cassert>
#include <iostream>
#include <memory>
#include <string>
#include <google/protobuf/compiler/parser.h>
#include <google/protobuf/descriptor.h>
#include <google/protobuf/descriptor.pb.h>
#include <google/protobuf/dynamic_message.h>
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
        "message Item { string name = 1; int32 qty = 2; }\n";
    google::protobuf::io::ArrayInputStream ais(proto_src.data(), static_cast<int>(proto_src.size()));
    SilentErrorCollector ec;
    google::protobuf::io::Tokenizer tok(&ais, &ec);
    google::protobuf::compiler::Parser parser;
    google::protobuf::FileDescriptorProto fdp;
    fdp.set_name("item.proto");
    assert(parser.Parse(&tok, &fdp) && ec.errors == 0);

    google::protobuf::DescriptorPool pool;
    const auto *file = pool.BuildFile(fdp);
    assert(file != nullptr);
    const auto *desc = file->FindMessageTypeByName("Item");
    google::protobuf::DynamicMessageFactory factory(&pool);
    std::unique_ptr<google::protobuf::Message> m(factory.GetPrototype(desc)->New());
    m->GetReflection()->SetString(m.get(), desc->FindFieldByName("name"), "gcpkg");
    m->GetReflection()->SetInt32(m.get(), desc->FindFieldByName("qty"), 42);

    std::string wire;
    assert(m->SerializeToString(&wire));
    std::cout << "protobuf umbrella OK msg=" << desc->name() << " wire_bytes=" << wire.size() << "\n";
    return 0;
}
