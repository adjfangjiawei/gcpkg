#include <DetourTileCache.h>
#include <iostream>

int main() {
    dtTileCache* tc = dtAllocTileCache();
    if (!tc) return 1;
    std::cout << "detour-tilecache allocated tiles=" << tc->getTileCount() << "\n";
    dtFreeTileCache(tc);
    return 0;
}
