#include <absl/base/call_once.h>
#include <absl/base/casts.h>
#include <absl/base/optimization.h>
#include <atomic>
#include <cassert>
#include <cstdint>
#include <iostream>
#include <thread>
#include <vector>

static absl::once_flag g_flag;
static std::atomic<int> g_init_count{0};

int main() {
    float f = 3.5f;
    uint32_t bits = absl::bit_cast<uint32_t>(f);
    assert(ABSL_PREDICT_TRUE(absl::bit_cast<float>(bits) == 3.5f));

    std::vector<std::thread> threads;
    for (int i = 0; i < 4; ++i) {
        threads.emplace_back([] {
            absl::call_once(g_flag, [] { g_init_count.fetch_add(1); });
        });
    }
    for (auto &t : threads) t.join();
    assert(g_init_count.load() == 1);
    std::cout << "bit_cast bits=0x" << std::hex << bits << std::dec
              << " call_once_count=" << g_init_count.load() << "\n";
    return 0;
}
