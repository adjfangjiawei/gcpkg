#include <iostream>
#include <kj/async.h>

int main() {
    kj::EventLoop loop;
    kj::WaitScope waitScope(loop);
    auto p = kj::Promise<int>(21).then([](int x) { return x * 2; });
    int val = p.wait(waitScope);
    std::cout << "kj-async result=" << val << "\n";
    return val == 42 ? 0 : 1;
}
