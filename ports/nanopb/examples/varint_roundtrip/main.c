#include <pb_encode.h>
#include <pb_decode.h>
#include <stdio.h>

int main(void) {
    uint8_t buf[32] = {0};
    pb_ostream_t os = pb_ostream_from_buffer(buf, sizeof(buf));
    if (!pb_encode_varint(&os, 123456u)) return 1;
    pb_istream_t is = pb_istream_from_buffer(buf, os.bytes_written);
    uint64_t val = 0;
    if (!pb_decode_varint(&is, &val)) return 2;
    printf("nanopb varint bytes=%zu val=%llu\n", os.bytes_written, (unsigned long long)val);
    return val == 123456u ? 0 : 3;
}
