#include <cpptrace/cpptrace.hpp>
#include <iostream>

int main() {
    auto trace = cpptrace::generate_trace();
    std::cout << "cpptrace frames=" << trace.frames.size() << "\n";
    return trace.frames.empty() ? 1 : 0;
}
