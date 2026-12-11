#include <EdUrlParser.h>
#include <cstdio>
#include <memory>

int main() {
    std::unique_ptr<EdUrlParser> u(EdUrlParser::parseUrl("https://example.org:8443/api/v1?ok=1"));
    if (!u) return 1;
    std::printf("urlparser scheme=%s host=%s port=%s path=%s\n",
                u->scheme.c_str(), u->hostName.c_str(), u->port.c_str(), u->path.c_str());
    return u->hostName == "example.org" ? 0 : 1;
}
