#include <backward.hpp>
#include <cassert>
#include <iostream>
#include <sstream>

static size_t capture_inner() {
    backward::StackTrace st;
    st.load_here(16);
    std::ostringstream oss;
    backward::Printer p;
    p.print(st, oss);
    assert(st.size() > 0);
    std::cout << "backward-cpp captured " << st.size() << " stack frames\n";
    return st.size();
}

int main() {
    assert(capture_inner() > 0);
    return 0;
}
