#include <backward.hpp>
#include <cassert>
#include <iostream>

int main() {
    backward::StackTrace st;
    st.load_here(8);
    backward::TraceResolver tr;
    tr.load_stacktrace(st);
    assert(st.size() > 0);
    auto trace = tr.resolve(st[0]);
    std::cout << "backward-cpp frame[0] addr=" << trace.addr
              << " obj=" << trace.object_filename << "\n";
    return 0;
}
