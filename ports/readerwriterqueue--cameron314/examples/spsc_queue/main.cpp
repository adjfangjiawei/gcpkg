#include <readerwriterqueue/readerwriterqueue.h>
#include <cstdio>

int main() {
    moodycamel::ReaderWriterQueue<int> q(16);
    q.enqueue(10);
    q.enqueue(20);
    int a = 0, b = 0;
    bool ok = q.try_dequeue(a) && q.try_dequeue(b);
    std::printf("readerwriterqueue ok=%d sum=%d\n", ok ? 1 : 0, a + b);
    return (ok && a + b == 30) ? 0 : 1;
}
