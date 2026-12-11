#include <soundtouch/SoundTouch.h>
#include <cstdio>

int main() {
    soundtouch::SoundTouch st;
    st.setSampleRate(44100);
    st.setChannels(1);
    st.setTempo(1.25f);
    float buf[256] = {0};
    st.putSamples(buf, 256);
    st.flush();
    std::printf("soundtouch version=%s queued=%u\n",
                st.getVersionString(), st.numSamples());
    return 0;
}
