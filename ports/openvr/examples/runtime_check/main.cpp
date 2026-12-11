#include <openvr/openvr.h>
#include <cstdio>

int main() {
    bool hmd = vr::VR_IsHmdPresent();
    bool rt = vr::VR_IsRuntimeInstalled();
    std::printf("openvr HMD=%d runtime=%d\n", (int)hmd, (int)rt);
    return 0;
}
