#include <picohttpparser.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    /* 1. Parse an HTTP/1.1 request with multiple headers. */
    const char *req =
        "POST /api/v1/install HTTP/1.1\r\n"
        "Host: registry.gcpkg.dev\r\n"
        "Content-Type: application/json\r\n"
        "Content-Length: 14\r\n"
        "\r\n";
    const char *method = NULL, *path = NULL;
    size_t mlen = 0, plen = 0, nh = 8;
    int minor = 0;
    struct phr_header hdrs[8];

    int rc = phr_parse_request(req, strlen(req), &method, &mlen, &path, &plen,
                               &minor, hdrs, &nh, 0);
    assert(rc == (int)strlen(req));
    assert(minor == 1 && nh == 3);
    assert(mlen == 4 && memcmp(method, "POST", 4) == 0);
    assert(plen == 15 && memcmp(path, "/api/v1/install", 15) == 0);

    /* 2. Parse an HTTP/1.1 response. */
    const char *resp = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n";
    int status = 0;
    const char *msg = NULL;
    size_t msglen = 0;
    nh = 8;
    int rrc = phr_parse_response(resp, strlen(resp), &minor, &status, &msg, &msglen,
                                 hdrs, &nh, 0);
    assert(rrc == (int)strlen(resp) && status == 200 && nh == 1);
    assert(msglen == 2 && memcmp(msg, "OK", 2) == 0);

    /* 3. Decode a chunked transfer body in-place. */
    char body[] = "5\r\ngcpkg\r\n4\r\n-ok!\r\n0\r\n\r\n";
    struct phr_chunked_decoder dec = { 0 };
    size_t bufsz = strlen(body);
    ssize_t dec_rc = phr_decode_chunked(&dec, body, &bufsz);
    assert(dec_rc >= 0 && bufsz == 9 && memcmp(body, "gcpkg-ok!", 9) == 0);

    printf("picohttpparser: %.*s %.*s -> %d %.*s body=%.*s\n",
           (int)mlen, method, (int)plen, path, status, (int)msglen, msg,
           (int)bufsz, body);
    return 0;
}
