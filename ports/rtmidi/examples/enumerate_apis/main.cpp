#include <rtmidi/RtMidi.h>
#include <cstdio>
#include <vector>

int main() {
    std::vector<RtMidi::Api> apis;
    RtMidi::getCompiledApi(apis);
    std::printf("rtmidi version=%s compiled_apis=%zu\n",
                RtMidi::getVersion().c_str(), apis.size());
    return 0;
}
