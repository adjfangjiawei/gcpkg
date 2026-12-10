#include <json_writer.h>
#include <iostream>
#include <sstream>

int main() {
    std::ostringstream os;
    JsonWriter w(os);
    w.StartObject();
    w.KeyValue("tool", "gcpkg");
    w.KeyValue("answer", 42);
    w.EndObject();
    std::string out = os.str();
    if (out.find("gcpkg") == std::string::npos || out.find("42") == std::string::npos) return 1;
    std::cout << "json-writer OK: " << out << "\n";
    return 0;
}
