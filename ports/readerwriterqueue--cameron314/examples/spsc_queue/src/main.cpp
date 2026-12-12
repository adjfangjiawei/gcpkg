#include <readerwriterqueue/readerwriterqueue.h>
#include <cassert>
#include <cstdio>

int main() {
    moodycamel::ReaderWriterQueue<int> q(16);
    assert(q.enqueue(10));
    assert(q.enqueue(20));
    int a = 0, b = 0;
    assert(q.try_dequeue(a) && q.try_dequeue(b));
    assert(a == 10 && b == 20 && a + b == 30);
    std::printf("readerwriterqueue SPSC verified: sum=%d\n", a + b);
    return 0;
}
