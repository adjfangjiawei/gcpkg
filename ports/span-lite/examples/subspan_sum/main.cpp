#include <nonstd/span.hpp>
#include <cstdio>

int main() {
    int arr[] = {2, 4, 6, 8, 10};
    nonstd::span<int> s(arr);
    auto tail = s.subspan(2);
    int sum = 0;
    for (int v : tail) sum += v;
    std::printf("span-lite tail_sum=%d\n", sum);
    return sum == 24 ? 0 : 1;
}
