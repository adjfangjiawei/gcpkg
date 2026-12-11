#include <mongoose.h>
#include <stdio.h>

int main(void) {
    struct mg_str json = mg_str("{\"pkg\":\"gcpkg\",\"ver\":715}");
    long ver = mg_json_get_long(json, "$.ver", -1);
    struct mg_http_message hm;
    const char *req = "GET /api/v1 HTTP/1.1\r\nHost: local\r\n\r\n";
    int n = mg_http_parse(req, strlen(req), &hm);
    printf("mongoose %s json.ver=%ld http_hdr=%d\n", MG_VERSION, ver, n);
    return (ver == 715 && n > 0) ? 0 : 1;
}
