#include <DetourNavMesh.h>
#include <iostream>
int main() {
    dtNavMesh *m = dtAllocNavMesh();
    std::cout << "CMake Detour alloc=" << (m != nullptr) << "\n";
    dtFreeNavMesh(m);
    return 0;
}
