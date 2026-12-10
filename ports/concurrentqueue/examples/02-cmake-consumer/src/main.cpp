#include <concurrentqueue/moodycamel/concurrentqueue.h>
#include <iostream>
int main() {
    moodycamel::ConcurrentQueue<int> q; q.enqueue(42);
    int v = 0; q.try_dequeue(v);
    std::cout << "CMake concurrentqueue v=" << v << "\n";
    return 0;
}
