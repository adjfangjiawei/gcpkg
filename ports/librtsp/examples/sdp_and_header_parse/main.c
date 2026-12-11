#include <sdp.h>
#include <rtsp-header-transport.h>
#include <stdio.h>

int main(void) {
    const char *sdp_txt =
        "v=0\r\n"
        "o=- 0 0 IN IP4 127.0.0.1\r\n"
        "s=gcpkg\r\n"
        "t=0 0\r\n"
        "m=video 5004 RTP/AVP 96\r\n"
        "a=rtpmap:96 H264/90000\r\n";
    sdp_t *sdp = sdp_parse(sdp_txt, 128);
    if (!sdp) return 1;
    int tracks = sdp_media_count(sdp);
    struct rtsp_header_transport_t tr[2];
    int ntr = rtsp_header_transport("RTP/AVP;unicast;client_port=8000-8001", tr, 2);
    printf("librtsp tracks=%d transports=%d\n", tracks, ntr);
    sdp_destroy(sdp);
    return (tracks == 1 && ntr == 1) ? 0 : 2;
}
