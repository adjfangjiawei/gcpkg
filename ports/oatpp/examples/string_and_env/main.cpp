#include <oatpp/core/base/Environment.hpp>
#include <oatpp/core/Types.hpp>
#include <cstdio>

int main() {
    oatpp::base::Environment::init();
    oatpp::String s("gcpkg-oatpp");
    std::printf("oatpp %s str=%s\n", OATPP_VERSION, s->c_str());
    int ok = (*s == "gcpkg-oatpp");
    oatpp::base::Environment::destroy();
    return ok ? 0 : 1;
}
