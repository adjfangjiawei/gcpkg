#include <Recast.h>
#include <cstdio>

int main() {
    rcContext ctx(false);
    rcHeightfield* hf = rcAllocHeightfield();
    if (!hf) return 1;
    const float bmin[3] = {0.0f, 0.0f, 0.0f};
    const float bmax[3] = {10.0f, 5.0f, 10.0f};
    bool ok = rcCreateHeightfield(&ctx, *hf, 10, 10, bmin, bmax, 1.0f, 0.5f);
    std::printf("recast heightfield ok=%d dims=%dx%d\n", ok ? 1 : 0, hf->width, hf->height);
    rcFreeHeightField(hf);
    return ok ? 0 : 1;
}
