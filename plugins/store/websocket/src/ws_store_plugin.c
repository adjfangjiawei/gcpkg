#include "PluginABI.h"
#include <libwebsockets.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#define GCPKG_PLUGIN_EXPORT __declspec(dllexport)
#else
#define GCPKG_PLUGIN_EXPORT __attribute__((visibility("default")))
#endif

/* Lua 5.4 LUA_TSTRING type tag in stable PluginABI */
#define GCPKG_LUA_TSTRING 4

static const gcpkg_plugin_api_t* g_api = NULL;

typedef struct ws_rpc_ctx {
    const char* request_json;
    size_t request_len;
    int sent;
    int done;
    int failed;
    char* response_buf;
    size_t response_len;
    size_t response_cap;
    const char* auth_token;
} ws_rpc_ctx_t;

static int ws_callback(struct lws* wsi, enum lws_callback_reasons reason,
                       void* user, void* in, size_t len) {
    (void)user;
    ws_rpc_ctx_t* ctx = (ws_rpc_ctx_t*)lws_context_user(lws_get_context(wsi));
    if (!ctx) return 0;

    switch (reason) {
        case LWS_CALLBACK_CLIENT_APPEND_HANDSHAKE_HEADER: {
            if (ctx->auth_token && ctx->auth_token[0]) {
                unsigned char** p = (unsigned char**)in;
                unsigned char* end = (*p) + len;
                char hdr[512];
                int n = snprintf(hdr, sizeof(hdr), "Bearer %s", ctx->auth_token);
                if (n <= 0 || (size_t)n >= sizeof(hdr)) {
                    ctx->failed = 1;
                    ctx->done = 1;
                    return -1;
                }
                if (lws_add_http_header_by_name(wsi, (const unsigned char*)"Authorization:",
                                                (const unsigned char*)hdr, n, p, end) != 0) {
                    ctx->failed = 1;
                    ctx->done = 1;
                    return -1;
                }
            }
            break;
        }
        case LWS_CALLBACK_CLIENT_ESTABLISHED:
            lws_callback_on_writable(wsi);
            break;
        case LWS_CALLBACK_CLIENT_WRITEABLE:
            if (!ctx->sent && ctx->request_json) {
                unsigned char* buf = (unsigned char*)malloc(LWS_PRE + ctx->request_len);
                if (!buf) { ctx->failed = 1; ctx->done = 1; return -1; }
                memcpy(buf + LWS_PRE, ctx->request_json, ctx->request_len);
                int written = lws_write(wsi, buf + LWS_PRE, ctx->request_len, LWS_WRITE_TEXT);
                free(buf);
                if (written < 0 || (size_t)written < ctx->request_len) {
                    ctx->failed = 1;
                    ctx->done = 1;
                    return -1;
                }
                ctx->sent = 1;
            }
            break;
        case LWS_CALLBACK_CLIENT_RECEIVE:
            if (in && len > 0) {
                if (ctx->response_len + len + 1 > ctx->response_cap) {
                    size_t ncap = (ctx->response_cap + len + 4096) * 2;
                    char* nb = (char*)realloc(ctx->response_buf, ncap);
                    if (!nb) { ctx->failed = 1; ctx->done = 1; return -1; }
                    ctx->response_buf = nb;
                    ctx->response_cap = ncap;
                }
                memcpy(ctx->response_buf + ctx->response_len, in, len);
                ctx->response_len += len;
                ctx->response_buf[ctx->response_len] = '\0';
            }
            if (lws_is_final_fragment(wsi)) {
                ctx->done = 1;
                return -1;
            }
            break;
        case LWS_CALLBACK_CLIENT_CONNECTION_ERROR:
            ctx->failed = 1;
            ctx->done = 1;
            break;
        case LWS_CALLBACK_CLIENT_CLOSED:
            ctx->done = 1;
            break;
        default:
            break;
    }
    return 0;
}

static int l_ws_rpc(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    if (!api) return 0;
    size_t hostLen = 0;
    const char* host = api->checklstring(L, 1, &hostLen);
    int port = (int)api->checkinteger(L, 2);
    size_t pathLen = 0;
    const char* path = api->checklstring(L, 3, &pathLen);
    int useTls = api->toboolean(L, 4);
    size_t reqLen = 0;
    const char* reqJson = api->checklstring(L, 5, &reqLen);
    const char* token = (api->gettop(L) >= 6 && api->type(L, 6) == GCPKG_LUA_TSTRING)
        ? api->tolstring(L, 6, NULL) : NULL;

    if (!host || hostLen == 0) {
        return api->raise_error(L, "websocket plugin: empty host");
    }
    if (port < 1 || port > 65535) {
        return api->raise_error(L, "websocket plugin: port out of range (1..65535)");
    }
    if (!path || pathLen == 0) {
        path = "/";
    }

    ws_rpc_ctx_t rpc;
    memset(&rpc, 0, sizeof(rpc));
    rpc.request_json = reqJson;
    rpc.request_len = reqLen;
    rpc.auth_token = token;

    static const struct lws_protocols protos[] = {
        { "gcpkg-rpc-v1", ws_callback, 0, 65536, 0, NULL, 0 },
        { NULL, NULL, 0, 0, 0, NULL, 0 }
    };

    struct lws_context_creation_info info;
    memset(&info, 0, sizeof(info));
    info.port = CONTEXT_PORT_NO_LISTEN;
    info.protocols = protos;
    info.user = &rpc;
    if (useTls) info.options = LWS_SERVER_OPTION_DO_SSL_GLOBAL_INIT;

    struct lws_context* lwsCtx = lws_create_context(&info);
    if (!lwsCtx) return api->raise_error(L, "websocket plugin: lws_create_context failed");

    struct lws_client_connect_info cci;
    memset(&cci, 0, sizeof(cci));
    cci.context = lwsCtx;
    cci.address = host;
    cci.port = port;
    cci.path = path;
    cci.host = host;
    cci.origin = host;
    cci.protocol = "gcpkg-rpc-v1";
    if (useTls) cci.ssl_connection = LCCSCF_USE_SSL;

    if (!lws_client_connect_via_info(&cci)) {
        lws_context_destroy(lwsCtx);
        return api->raise_error(L, "websocket plugin: connection initiation failed");
    }

    int spins = 0;
    while (!rpc.done && spins < 600) {
        if (api->abi_minor >= 1 && api->is_interrupted && api->is_interrupted()) {
            rpc.failed = 1;
            break;
        }
        lws_service(lwsCtx, 50);
        ++spins;
    }
    lws_context_destroy(lwsCtx);

    if (rpc.failed || !rpc.response_buf) {
        free(rpc.response_buf);
        return api->raise_error(L, "websocket plugin: RPC transfer failed or timed out");
    }
    api->pushlstring(L, rpc.response_buf, rpc.response_len);
    free(rpc.response_buf);
    return 1;
}

GCPKG_PLUGIN_EXPORT int gcpkg_plugin_entry(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    if (!api || api->abi_version != GCPKG_PLUGIN_ABI_MAJOR) return 0;
    g_api = api;
    api->createtable(L, 0, 2);
    api->pushcclosure(L, l_ws_rpc, 0);
    api->setfield(L, -2, "rpc");
    api->pushstring(L, "websocket");
    api->setfield(L, -2, "name");
    return 1;
}
