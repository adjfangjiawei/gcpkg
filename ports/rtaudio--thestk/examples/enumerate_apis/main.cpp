#include <rtaudio/RtAudio.h>
#include <cstdio>
#include <vector>

int main() {
    std::vector<RtAudio::Api> apis;
    RtAudio::getCompiledApi(apis);
    std::printf("rtaudio version=%s compiled_apis=%zu\n",
                RtAudio::getVersion().c_str(), apis.size());
    return 0;
}
