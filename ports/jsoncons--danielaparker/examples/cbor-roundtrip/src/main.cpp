#include <jsoncons/json.hpp>
#include <jsoncons_ext/cbor/cbor.hpp>
#include <iostream>
#include <vector>

int main() {
    jsoncons::json j;
    j["id"] = 123;
    j["ok"] = true;
    std::vector<uint8_t> bytes;
    jsoncons::cbor::encode_cbor(j, bytes);
    auto back = jsoncons::cbor::decode_cbor<jsoncons::json>(bytes);
    if (back["id"].as<int>() != 123) return 1;
    std::cout << "jsoncons CBOR OK: bytes=" << bytes.size() << "\n";
    return 0;
}
