#include <picohttpparser.h>
#include <picohttpparser.c>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *req = "GET /index.html HTTP/1.1\r\nHost: example.com\r\n\r\n";
    const char *method = NULL, *path = NULL;
    size_t mlen = 0, plen = 0, nh = 8;
    int minor = 0;
    struct phr_header hdrs[8];
    int rc = phr_parse_request(req, strlen(req), &method, &mlen, &path, &plen, &minor, hdrs, &nh, 0);
    printf("picohttpparser rc=%d method=%.*s path=%.*s hdrs=%zu\n", rc, (int)mlen, method, (int)plen, path, nh);
    return (rc > 0 && nh == 1 && minor == 1) ? 0 : 1;
}
