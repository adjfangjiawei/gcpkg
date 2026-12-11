#include <draco/core/cycle_timer.h>
#include <iostream>
int main() {
    draco::DracoTimer timer;
    timer.Start();
    timer.Stop();
    std::cout << "draco CMake consumer OK: elapsed_ms=" << timer.GetInMs() << "\n";
    return 0;
}
