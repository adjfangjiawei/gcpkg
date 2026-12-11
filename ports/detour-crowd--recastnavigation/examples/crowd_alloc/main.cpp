#include <DetourCrowd.h>
#include <iostream>

int main() {
    dtCrowd* crowd = dtAllocCrowd();
    if (!crowd) return 1;
    std::cout << "detour-crowd allocated max_agents=" << crowd->getAgentCount() << "\n";
    dtFreeCrowd(crowd);
    return 0;
}
