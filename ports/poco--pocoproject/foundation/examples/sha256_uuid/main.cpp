#include <Poco/SHA2Engine.h>
#include <Poco/DigestEngine.h>
#include <Poco/UUIDGenerator.h>
#include <iostream>

int main() {
    Poco::SHA2Engine sha(Poco::SHA2Engine::SHA_256);
    sha.update("gcpkg-poco");
    std::string hex = Poco::DigestEngine::digestToHex(sha.digest());
    auto uuid = Poco::UUIDGenerator::defaultGenerator().createRandom().toString();
    std::cout << "poco-foundation sha256=" << hex.substr(0, 16) << " uuid=" << uuid << "\n";
    return (hex.size() == 64 && !uuid.empty()) ? 0 : 1;
}
