#include <range/v3/all.hpp>
#include <cstdio>
#include <vector>

int main() {
    std::vector<int> nums = {1, 2, 3, 4, 5, 6};
    auto evens_sq = nums
        | ranges::views::filter([](int x) { return x % 2 == 0; })
        | ranges::views::transform([](int x) { return x * x; });
    int sum = ranges::accumulate(evens_sq, 0);
    std::printf("range-v3 sum=%d\n", sum);
    return sum == 56 ? 0 : 1;
}
