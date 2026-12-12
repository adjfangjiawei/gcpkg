#include <cassert>
#include <iostream>
#include <memory>
#include <string>
#include <google/protobuf/descriptor.h>
#include <google/protobuf/descriptor.pb.h>
#include <google/protobuf/dynamic_message.h>
#include <google/protobuf/json/json.h>

int main() {
    google::protobuf::FileDescriptorProto fdp;
    fdp.set_name("demo.proto");
    fdp.set_syntax("proto3");
    auto *msg = fdp.add_message_type();
    msg->set_name("Greeting");
    auto *f1 = msg->add_field();
    f1->set_name("text");
    f1->set_number(1);
    f1->set_label(google::protobuf::FieldDescriptorProto::LABEL_OPTIONAL);
    f1->set_type(google::protobuf::FieldDescriptorProto::TYPE_STRING);

    google::protobuf::DescriptorPool pool;
    const auto *file = pool.BuildFile(fdp);
    assert(file != nullptr);
    const auto *desc = file->FindMessageTypeByName("Greeting");
    assert(desc != nullptr);

    google::protobuf::DynamicMessageFactory factory(&pool);
    std::unique_ptr<google::protobuf::Message> m(factory.GetPrototype(desc)->New());
    const auto *refl = m->GetReflection();
    const auto *fld = desc->FindFieldByName("text");
    refl->SetString(m.get(), fld, "hello-protobuf-full");

    std::string bytes;
    assert(m->SerializeToString(&bytes));

    std::unique_ptr<google::protobuf::Message> m2(factory.GetPrototype(desc)->New());
    assert(m2->ParseFromString(bytes));
    assert(m2->GetReflection()->GetString(*m2, fld) == "hello-protobuf-full");

    std::string json_out;
    auto st = google::protobuf::json::MessageToJsonString(*m2, &json_out);
    assert(st.ok());
    std::cout << "protobuf-full OK json=" << json_out << "\n";
    return 0;
}
