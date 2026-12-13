/*
 * Compiled-.so TCP Echo Server Plugin for gcpkg (`ports/echo-server--gcpkg`).
 * Uses the portable versioned `gcpkg_vtable` C ABI (`PluginABI.h`, ZERO liblua linking).
 */
#include "PluginABI.h"

#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static const gcpkg_plugin_api_t* g_api = NULL;
static volatile sig_atomic_t g_stop = 0;

static void on_signal(int sig) {
    (void)sig;
    g_stop = 1;
}

static int l_listen_bind(gcpkg_lua_state* L) {
    size_t hostLen = 0;
    const char* host = g_api->checklstring(L, 1, &hostLen);
    int port = (int)g_api->checkinteger(L, 2);

    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) {
        return g_api->raise_error(L, "echo-server: socket() failed");
    }
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons((uint16_t)port);
    if (inet_pton(AF_INET, host, &addr.sin_addr) != 1) {
        close(fd);
        return g_api->raise_error(L, "echo-server: invalid IPv4 host address");
    }

    if (bind(fd, (struct sockaddr*)&addr, sizeof(addr)) < 0) {
        close(fd);
        return g_api->raise_error(L, "echo-server: bind() failed");
    }
    if (listen(fd, 16) < 0) {
        close(fd);
        return g_api->raise_error(L, "echo-server: listen() failed");
    }

    struct sockaddr_in actual;
    socklen_t actualLen = sizeof(actual);
    int boundPort = port;
    if (getsockname(fd, (struct sockaddr*)&actual, &actualLen) == 0) {
        boundPort = (int)ntohs(actual.sin_port);
    }

    g_api->pushinteger(L, (int64_t)fd);
    g_api->pushinteger(L, (int64_t)boundPort);
    return 2;
}

static int l_serve_loop(gcpkg_lua_state* L) {
    int srvFd = (int)g_api->checkinteger(L, 1);
    int maxClients = (int)g_api->checkinteger(L, 2);

    g_stop = 0;
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = on_signal;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);

    int served = 0;
    while (!g_stop) {
        struct sockaddr_in cliAddr;
        socklen_t cliLen = sizeof(cliAddr);
        int cliFd = accept(srvFd, (struct sockaddr*)&cliAddr, &cliLen);
        if (cliFd < 0) {
            if (errno == EINTR) continue;
            break;
        }
        char buf[4096];
        for (;;) {
            ssize_t n = recv(cliFd, buf, sizeof(buf), 0);
            if (n <= 0) break;
            ssize_t sent = 0;
            while (sent < n) {
                ssize_t w = send(cliFd, buf + sent, (size_t)(n - sent), 0);
                if (w <= 0) break;
                sent += w;
            }
        }
        close(cliFd);
        served++;
        if (maxClients > 0 && served >= maxClients) break;
    }

    g_api->pushinteger(L, (int64_t)served);
    return 1;
}

static int l_close_fd(gcpkg_lua_state* L) {
    int fd = (int)g_api->checkinteger(L, 1);
    if (fd >= 0) close(fd);
    g_api->pushboolean(L, 1);
    return 1;
}

int gcpkg_open_echo_server(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    if (!api || api->abi_version != GCPKG_PLUGIN_ABI_VERSION) {
        return 0;
    }
    g_api = api;
    api->createtable(L, 0, 3);

    api->pushcclosure(L, l_listen_bind, 0);
    api->setfield(L, -2, "listen_bind");

    api->pushcclosure(L, l_serve_loop, 0);
    api->setfield(L, -2, "serve_loop");

    api->pushcclosure(L, l_close_fd, 0);
    api->setfield(L, -2, "close_fd");
    return 1;
}
