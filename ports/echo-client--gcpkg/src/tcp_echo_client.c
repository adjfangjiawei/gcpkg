/*
 * Compiled-.so TCP Echo Client Plugin for gcpkg (`ports/echo-client--gcpkg`).
 * Uses the portable versioned `gcpkg_vtable` C ABI (`PluginABI.h`, ZERO liblua linking).
 */
#include "PluginABI.h"

#include <arpa/inet.h>
#include <netinet/in.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static const gcpkg_plugin_api_t* g_api = NULL;

static int l_echo_once(gcpkg_lua_state* L) {
    size_t hostLen = 0, msgLen = 0;
    const char* host = g_api->checklstring(L, 1, &hostLen);
    int port = (int)g_api->checkinteger(L, 2);
    const char* msg = g_api->checklstring(L, 3, &msgLen);

    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) {
        return g_api->raise_error(L, "echo-client: socket() failed");
    }

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons((uint16_t)port);
    if (inet_pton(AF_INET, host, &addr.sin_addr) != 1) {
        close(fd);
        return g_api->raise_error(L, "echo-client: invalid IPv4 host address");
    }

    if (connect(fd, (struct sockaddr*)&addr, sizeof(addr)) < 0) {
        close(fd);
        return g_api->raise_error(L, "echo-client: connect() failed");
    }

    size_t sent = 0;
    while (sent < msgLen) {
        ssize_t w = send(fd, msg + sent, msgLen - sent, 0);
        if (w <= 0) {
            close(fd);
            return g_api->raise_error(L, "echo-client: send() failed");
        }
        sent += (size_t)w;
    }
    shutdown(fd, SHUT_WR);

    size_t cap = msgLen + 256;
    char* reply = (char*)malloc(cap);
    if (!reply) {
        close(fd);
        return g_api->raise_error(L, "echo-client: out of memory");
    }
    size_t total = 0;
    for (;;) {
        if (total + 512 > cap) {
            cap *= 2;
            char* next = (char*)realloc(reply, cap);
            if (!next) {
                free(reply);
                close(fd);
                return g_api->raise_error(L, "echo-client: out of memory");
            }
            reply = next;
        }
        ssize_t n = recv(fd, reply + total, cap - total, 0);
        if (n <= 0) break;
        total += (size_t)n;
    }
    close(fd);

    g_api->pushlstring(L, reply, total);
    free(reply);
    return 1;
}

int gcpkg_open_echo_client(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    if (!api || api->abi_version != GCPKG_PLUGIN_ABI_VERSION) {
        return 0;
    }
    g_api = api;
    api->createtable(L, 0, 1);

    api->pushcclosure(L, l_echo_once, 0);
    api->setfield(L, -2, "echo_once");
    return 1;
}
