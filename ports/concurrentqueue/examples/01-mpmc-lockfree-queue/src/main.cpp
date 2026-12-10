#include <cassert>
#include <concurrentqueue/moodycamel/concurrentqueue.h>
#include <iostream>
#include <thread>
int main() {
    moodycamel::ConcurrentQueue<int> q;
    std::thread prod([&] { for (int i = 1; i <= 100; ++i) q.enqueue(i); });
    prod.join();
    int sum = 0, item = 0;
    while (q.try_dequeue(item)) sum += item;
    assert(sum == 5050);
    std::cout << "concurrentqueue MPMC sum(1..100)=" << sum << "\n";
    return 0;
}
