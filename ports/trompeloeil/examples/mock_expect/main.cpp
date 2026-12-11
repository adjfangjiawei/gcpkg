#include <trompeloeil.hpp>
#include <cstdio>

struct Service {
    virtual ~Service() = default;
    virtual int compute(int x) = 0;
};

struct MockService : Service {
    MAKE_MOCK1(compute, int(int), override);
};

int main() {
    MockService mock;
    REQUIRE_CALL(mock, compute(21)).RETURN(42);
    int r = mock.compute(21);
    std::printf("trompeloeil mock returned=%d\n", r);
    return r == 42 ? 0 : 1;
}
