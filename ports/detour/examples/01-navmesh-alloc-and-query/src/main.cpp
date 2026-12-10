#include <DetourNavMesh.h>
#include <DetourNavMeshQuery.h>
#include <cassert>
#include <iostream>
int main() {
    dtNavMesh *mesh = dtAllocNavMesh();
    dtNavMeshQuery *query = dtAllocNavMeshQuery();
    assert(mesh != nullptr && query != nullptr);
    dtNavMeshParams params{};
    params.tileWidth = 32.0f;
    params.tileHeight = 32.0f;
    params.maxTiles = 16;
    params.maxPolys = 1024;
    assert(dtStatusSucceed(mesh->init(&params)));
    assert(dtStatusSucceed(query->init(mesh, 256)));
    std::cout << "Detour NavMesh + NavMeshQuery initialized OK (maxTiles=" << mesh->getMaxTiles() << ")\n";
    dtFreeNavMeshQuery(query);
    dtFreeNavMesh(mesh);
    return 0;
}
