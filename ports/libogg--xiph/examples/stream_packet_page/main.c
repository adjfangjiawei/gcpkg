#include <ogg/ogg.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    ogg_stream_state os;
    if (ogg_stream_init(&os, 12345) != 0) return 1;
    unsigned char data[] = "hello-ogg-packet";
    ogg_packet pkt = {0};
    pkt.packet = data;
    pkt.bytes = (long)sizeof(data);
    pkt.b_o_s = 1;
    pkt.e_o_s = 1;
    ogg_stream_packetin(&os, &pkt);
    ogg_page og;
    int got = ogg_stream_flush(&os, &og);
    printf("ogg page got=%d header=%ld body=%ld\n", got, og.header_len, og.body_len);
    ogg_stream_clear(&os);
    return (got != 0 && og.body_len == (long)sizeof(data)) ? 0 : 2;
}
