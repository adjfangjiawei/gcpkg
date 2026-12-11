#include <argh.h>
#include <iostream>

int main() {
    const char *argv[] = { "app", "--mode=fast" };
    argh::parser p(2, argv);
    std::cout << "CMake argh mode=" << p("mode").str() << "\n";
    return 0;
}
