#include <gsl/gsl>
#include <cstdio>

int main() {
    int arr[] = { 10, 20, 30, 40 };
    gsl::span<int> s(arr);
    int sum = 0;
    for (int x : s) sum += x;
    int n = gsl::narrow_cast<int>(s.size());
    std::printf("ms-gsl size=%d sum=%d\n", n, sum);
    return (n == 4 && sum == 100) ? 0 : 1;
}
