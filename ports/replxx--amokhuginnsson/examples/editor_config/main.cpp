#include <replxx.hxx>
#include <cstdio>

int main() {
    replxx::Replxx rx;
    rx.set_max_history_size(128);
    rx.history_add("help");
    rx.history_add("quit");
    std::printf("replxx history_size=%d\n", rx.history_size());
    return rx.history_size() == 2 ? 0 : 1;
}
