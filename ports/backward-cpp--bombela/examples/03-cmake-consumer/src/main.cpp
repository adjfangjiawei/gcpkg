#include <backward.hpp>
#include <iostream>

int main() {
    backward::StackTrace st;
    st.load_here(4);
    std::cout << "CMake backward-cpp frames=" << st.size() << "\n";
    return 0;
}
