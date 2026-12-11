#include <maddy/parser.h>
#include <cstdio>
#include <memory>
#include <sstream>
#include <string>

int main() {
    auto parser = std::make_shared<maddy::Parser>();
    std::stringstream ss("# Hello gcpkg\n\n*item*");
    std::string html = parser->Parse(ss);
    std::printf("maddy html: %s\n", html.c_str());
    return html.find("<h1>Hello gcpkg</h1>") != std::string::npos ? 0 : 1;
}
