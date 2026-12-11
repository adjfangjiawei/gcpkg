#include <cista/reflection/for_each_field.h>
#include <iostream>
struct S { int a = 10; int b = 32; };
int main() {
    S s; int sum = 0;
    cista::for_each_field(s, [&](auto &&f) { sum += f; });
    std::cout << "CMake cista reflect sum=" << sum << "\n";
    return 0;
}
