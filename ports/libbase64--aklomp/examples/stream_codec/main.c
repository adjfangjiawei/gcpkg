#include <libbase64.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    struct base64_state st;
    base64_stream_encode_init(&st, 0);
    char out[128] = {0};
    size_t n1 = 0, n2 = 0, nf = 0;
    base64_stream_encode(&st, "foo", 3, out, &n1);
    base64_stream_encode(&st, "bar!", 4, out + n1, &n2);
    base64_stream_encode_final(&st, out + n1 + n2, &nf);
    size_t total = n1 + n2 + nf;
    printf("stream=%.*s\n", (int)total, out);
    return (total == 12 && memcmp(out, "Zm9vYmFyIQ==", 12) == 0) ? 0 : 1;
}
