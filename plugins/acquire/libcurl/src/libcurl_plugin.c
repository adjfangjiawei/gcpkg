#include "PluginABI.h"
#include <curl/curl.h>
#include <ctype.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#else
#include <pthread.h>
#include <unistd.h>
#endif

typedef struct {
    FILE* fp;
    uint64_t written;
    uint64_t max_bytes;
    int overflow;
} file_sink_t;

typedef struct {
    char* data;
    size_t len;
    size_t cap;
    size_t max_bytes;
    int overflow;
} mem_sink_t;

static int api_is_interrupted(const gcpkg_plugin_api_t* api) {
    if (!api || api->abi_minor < 1) return 0;
    if (api->struct_size < offsetof(gcpkg_plugin_api_t, is_interrupted) + sizeof(api->is_interrupted)) {
        return 0;
    }
    return (api->is_interrupted && api->is_interrupted()) ? 1 : 0;
}

static int is_head_method(const char* m) {
    if (!m) return 0;
    return (toupper((unsigned char)m[0]) == 'H' &&
            toupper((unsigned char)m[1]) == 'E' &&
            toupper((unsigned char)m[2]) == 'A' &&
            toupper((unsigned char)m[3]) == 'D' &&
            m[4] == '\0');
}

static void sleep_ms_interruptible(const gcpkg_plugin_api_t* api, int ms) {
    int remaining = ms;
    while (remaining > 0) {
        if (api_is_interrupted(api)) return;
        int slice = remaining > 50 ? 50 : remaining;
#ifdef _WIN32
        Sleep((DWORD)slice);
#else
        usleep((useconds_t)(slice * 1000));
#endif
        remaining -= slice;
    }
}

static int is_transient_error(CURLcode res, long httpCode) {
    switch (res) {
        case CURLE_COULDNT_RESOLVE_HOST:
        case CURLE_COULDNT_RESOLVE_PROXY:
        case CURLE_COULDNT_CONNECT:
        case CURLE_PARTIAL_FILE:
        case CURLE_OPERATION_TIMEDOUT:
        case CURLE_GOT_NOTHING:
        case CURLE_SEND_ERROR:
        case CURLE_RECV_ERROR:
#ifdef CURLE_HTTP2
        case CURLE_HTTP2:
#endif
#ifdef CURLE_HTTP2_STREAM
        case CURLE_HTTP2_STREAM:
#endif
            return 1;
        case CURLE_HTTP_RETURNED_ERROR:
            return (httpCode == 408 || httpCode == 429 ||
                    httpCode == 500 || httpCode == 502 ||
                    httpCode == 503 || httpCode == 504);
        default:
            return 0;
    }
}

static size_t file_write_cb(void* ptr, size_t size, size_t nmemb, void* stream) {
    file_sink_t* sink = (file_sink_t*)stream;
    size_t n = size * nmemb;
    if (sink->max_bytes > 0 && sink->written + (uint64_t)n > sink->max_bytes) {
        sink->overflow = 1;
        return 0;
    }
    size_t w = fwrite(ptr, 1, n, sink->fp);
    sink->written += (uint64_t)w;
    return w;
}

static size_t mem_write_cb(void* ptr, size_t size, size_t nmemb, void* stream) {
    mem_sink_t* sink = (mem_sink_t*)stream;
    size_t n = size * nmemb;
    if (sink->max_bytes > 0 && sink->len + n > sink->max_bytes) {
        sink->overflow = 1;
        return 0;
    }
    if (sink->len + n + 1 > sink->cap) {
        size_t newCap = sink->cap ? sink->cap * 2 : 4096;
        while (newCap < sink->len + n + 1) newCap *= 2;
        char* next = (char*)realloc(sink->data, newCap);
        if (!next) return 0;
        sink->data = next;
        sink->cap = newCap;
    }
    memcpy(sink->data + sink->len, ptr, n);
    sink->len += n;
    sink->data[sink->len] = '\0';
    return n;
}

/* Keeps ONLY the final HTTP response header block (skips 1xx, 3xx redirects, and proxy CONNECT tunnels). */
static size_t final_header_cb(void* ptr, size_t size, size_t nmemb, void* stream) {
    mem_sink_t* sink = (mem_sink_t*)stream;
    size_t n = size * nmemb;
    if (n >= 5 && memcmp(ptr, "HTTP/", 5) == 0) {
        sink->len = 0;
        if (sink->data) sink->data[0] = '\0';
    }
    return mem_write_cb(ptr, size, nmemb, stream);
}

static int progress_cb(void* clientp, curl_off_t dltotal, curl_off_t dlnow,
                       curl_off_t ultotal, curl_off_t ulnow) {
    (void)dltotal; (void)dlnow; (void)ultotal; (void)ulnow;
    const gcpkg_plugin_api_t* api = (const gcpkg_plugin_api_t*)clientp;
    if (api_is_interrupted(api)) {
        return 1; /* abort transfer cleanly on SIGINT/SIGTERM */
    }
    return 0;
}

/* Thread-safe immutable pointer + once-guarded curl_global_init */
static const gcpkg_plugin_api_t* g_api = NULL;
static volatile unsigned long g_part_seq = 0;

#ifdef _WIN32
static INIT_ONCE g_curl_once = INIT_ONCE_STATIC_INIT;
static BOOL CALLBACK init_curl_win(PINIT_ONCE once, PVOID param, PVOID* ctx) {
    (void)once; (void)param; (void)ctx;
    curl_global_init(CURL_GLOBAL_DEFAULT);
    return TRUE;
}
static void ensure_curl_global(void) {
    InitOnceExecuteOnce(&g_curl_once, init_curl_win, NULL, NULL);
}
static unsigned long long current_pid(void) {
    return (unsigned long long)GetCurrentProcessId();
}
static unsigned long next_seq(void) {
    return (unsigned long)InterlockedIncrement(&g_part_seq);
}
#else
static pthread_once_t g_curl_once = PTHREAD_ONCE_INIT;
static void init_curl_posix(void) {
    curl_global_init(CURL_GLOBAL_DEFAULT);
}
static void ensure_curl_global(void) {
    pthread_once(&g_curl_once, init_curl_posix);
}
static unsigned long long current_pid(void) {
    return (unsigned long long)getpid();
}
static unsigned long next_seq(void) {
    return __sync_add_and_fetch(&g_part_seq, 1);
}
#endif

static void apply_common_opts(CURL* curl, const gcpkg_plugin_api_t* api, gcpkg_lua_state* L,
                              int optsIdx, struct curl_slist** outHeaders,
                              uint64_t* outMaxBytes, int* outAttempts) {
    const char* proxyUrl = NULL;
    const char* noProxy = NULL;
    const char* caFile = NULL;
    const char* method = NULL;
    int64_t timeoutSec = 300;
    int64_t connectTimeout = 20;
    int attempts = 3;

    if (optsIdx > 0 && api->gettop(L) >= optsIdx && api->type(L, optsIdx) == 5 /* LUA_TTABLE */) {
        api->getfield(L, optsIdx, "proxy");
        if (api->type(L, -1) == 4) proxyUrl = api->tolstring(L, -1, NULL);
        api->settop(L, -2);

        api->getfield(L, optsIdx, "no_proxy");
        if (api->type(L, -1) == 4) noProxy = api->tolstring(L, -1, NULL);
        api->settop(L, -2);

        api->getfield(L, optsIdx, "ca_file");
        if (api->type(L, -1) == 4) caFile = api->tolstring(L, -1, NULL);
        api->settop(L, -2);

        api->getfield(L, optsIdx, "method");
        if (api->type(L, -1) == 4) method = api->tolstring(L, -1, NULL);
        api->settop(L, -2);

        api->getfield(L, optsIdx, "timeout");
        if (api->type(L, -1) == 3) timeoutSec = api->tointeger(L, -1);
        api->settop(L, -2);

        api->getfield(L, optsIdx, "connect_timeout");
        if (api->type(L, -1) == 3) connectTimeout = api->tointeger(L, -1);
        api->settop(L, -2);

        api->getfield(L, optsIdx, "attempts");
        if (api->type(L, -1) == 3) {
            int64_t a = api->tointeger(L, -1);
            if (a >= 1 && a <= 10) attempts = (int)a;
        }
        api->settop(L, -2);

        if (outMaxBytes) {
            api->getfield(L, optsIdx, "max_bytes");
            if (api->type(L, -1) == 3) {
                int64_t mb = api->tointeger(L, -1);
                if (mb > 0) *outMaxBytes = (uint64_t)mb;
            }
            api->settop(L, -2);
        }

        if (outHeaders) {
            api->getfield(L, optsIdx, "headers");
            if (api->type(L, -1) == 5) {
                for (int64_t i = 1;; ++i) {
                    api->rawgeti(L, -1, i);
                    if (api->type(L, -1) != 4) { api->settop(L, -2); break; }
                    const char* hdr = api->tolstring(L, -1, NULL);
                    if (hdr && hdr[0]) *outHeaders = curl_slist_append(*outHeaders, hdr);
                    api->settop(L, -2);
                }
            }
            api->settop(L, -2);
        }
    }
    if (outAttempts) *outAttempts = attempts;

    curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
    curl_easy_setopt(curl, CURLOPT_MAXREDIRS, 10L);
    curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, (long)connectTimeout);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, (long)timeoutSec);
    curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(curl, CURLOPT_SSL_VERIFYPEER, 1L);
    curl_easy_setopt(curl, CURLOPT_SSL_VERIFYHOST, 2L);
    curl_easy_setopt(curl, CURLOPT_USERAGENT, "gcpkg-libcurl/1.0");
    if (is_head_method(method)) {
        curl_easy_setopt(curl, CURLOPT_NOBODY, 1L);
    } else if (method && method[0] != '\0') {
        curl_easy_setopt(curl, CURLOPT_CUSTOMREQUEST, method);
    }

    /* Boundary #57 security hardening: strictly allow ONLY http & https (block file:// SSRF!) */
#if LIBCURL_VERSION_NUM >= 0x075500
    curl_easy_setopt(curl, CURLOPT_PROTOCOLS_STR, "http,https");
    curl_easy_setopt(curl, CURLOPT_REDIR_PROTOCOLS_STR, "http,https");
#else
    curl_easy_setopt(curl, CURLOPT_PROTOCOLS, CURLPROTO_HTTP | CURLPROTO_HTTPS);
    curl_easy_setopt(curl, CURLOPT_REDIR_PROTOCOLS, CURLPROTO_HTTP | CURLPROTO_HTTPS);
#endif

    if (caFile && caFile[0] != '\0') curl_easy_setopt(curl, CURLOPT_CAINFO, caFile);
    /* Always set CURLOPT_PROXY + CURLOPT_NOPROXY explicitly so libcurl NEVER reads ambient host http_proxy env! */
    if (proxyUrl && proxyUrl[0] != '\0') {
        curl_easy_setopt(curl, CURLOPT_PROXY, proxyUrl);
        curl_easy_setopt(curl, CURLOPT_NOPROXY, (noProxy && noProxy[0] != '\0') ? noProxy : "");
    } else {
        curl_easy_setopt(curl, CURLOPT_PROXY, "");
        curl_easy_setopt(curl, CURLOPT_NOPROXY, "*");
    }
    if (outHeaders && *outHeaders) curl_easy_setopt(curl, CURLOPT_HTTPHEADER, *outHeaders);

    curl_easy_setopt(curl, CURLOPT_NOPROGRESS, 0L);
    curl_easy_setopt(curl, CURLOPT_XFERINFOFUNCTION, progress_cb);
    curl_easy_setopt(curl, CURLOPT_XFERINFODATA, (void*)api);
}

static int do_download(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    if (!api) return 0;

    size_t urlLen = 0, dstLen = 0;
    const char* url = api->checklstring(L, 1, &urlLen);
    const char* dst = api->checklstring(L, 2, &dstLen);

    size_t partLen = dstLen + 64;
    char* partPath = (char*)malloc(partLen);
    if (!partPath) return api->raise_error(L, "libcurl plugin: out of memory");
    snprintf(partPath, partLen, "%s.part.%llu.%lu", dst, current_pid(), next_seq());

    CURLcode res = CURLE_FAILED_INIT;
    long httpCode = 0;
    int overflow = 0;
    int attempts = 3;

    for (int attempt = 1; attempt <= attempts; ++attempt) {
        if (api_is_interrupted(api)) {
            res = CURLE_ABORTED_BY_CALLBACK;
            break;
        }
        remove(partPath);
        FILE* fp = fopen(partPath, "wb");
        if (!fp) {
            free(partPath);
            return api->raise_error(L, "libcurl plugin: cannot open destination file for writing");
        }
        CURL* curl = curl_easy_init();
        if (!curl) {
            fclose(fp);
            remove(partPath);
            free(partPath);
            return api->raise_error(L, "libcurl plugin: curl_easy_init failed");
        }
        struct curl_slist* headers = NULL;
        file_sink_t sink = { fp, 0, 0, 0 };
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, file_write_cb);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &sink);
        curl_easy_setopt(curl, CURLOPT_FAILONERROR, 1L);
        apply_common_opts(curl, api, L, 3, &headers, &sink.max_bytes, &attempts);

        res = curl_easy_perform(curl);
        httpCode = 0;
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &httpCode);
        if (headers) curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        int closeRc = fclose(fp);
        overflow = sink.overflow;

        if (res == CURLE_OK && !overflow && closeRc == 0) {
            break;
        }
        remove(partPath);
        if (overflow || closeRc != 0 || api_is_interrupted(api) || !is_transient_error(res, httpCode)) {
            break;
        }
        if (attempt < attempts) {
            sleep_ms_interruptible(api, 250 * attempt);
        }
    }

    if (res != CURLE_OK || overflow) {
        remove(partPath);
        free(partPath);
        char msg[512];
        if (overflow) {
            snprintf(msg, sizeof(msg), "libcurl download exceeded max_bytes quota");
        } else {
            snprintf(msg, sizeof(msg), "libcurl download failed (%s, HTTP %ld)",
                     curl_easy_strerror(res), httpCode);
        }
        return api->raise_error(L, msg);
    }

#ifdef _WIN32
    if (!MoveFileExA(partPath, dst, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
        remove(partPath);
        free(partPath);
        return api->raise_error(L, "libcurl plugin: atomic MoveFileExA failed");
    }
#else
    if (rename(partPath, dst) != 0) {
        remove(partPath);
        free(partPath);
        return api->raise_error(L, "libcurl plugin: atomic rename failed");
    }
#endif
    free(partPath);
    api->pushstring(L, dst);
    return 1;
}

static int do_request(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    if (!api) return 0;

    const char* url = api->checklstring(L, 1, NULL);
    CURLcode res = CURLE_FAILED_INIT;
    long httpCode = 0;
    mem_sink_t bodySink = { NULL, 0, 0, 64ULL * 1024ULL * 1024ULL, 0 };
    mem_sink_t hdrSink = { NULL, 0, 0, 256ULL * 1024ULL, 0 };
    int attempts = 1;

    for (int attempt = 1; attempt <= attempts; ++attempt) {
        if (api_is_interrupted(api)) {
            res = CURLE_ABORTED_BY_CALLBACK;
            break;
        }
        free(bodySink.data); bodySink.data = NULL; bodySink.len = 0; bodySink.cap = 0; bodySink.overflow = 0;
        free(hdrSink.data);  hdrSink.data = NULL;  hdrSink.len = 0;  hdrSink.cap = 0;  hdrSink.overflow = 0;
        bodySink.max_bytes = 64ULL * 1024ULL * 1024ULL;
        hdrSink.max_bytes = 256ULL * 1024ULL;

        CURL* curl = curl_easy_init();
        if (!curl) {
            free(bodySink.data);
            free(hdrSink.data);
            return api->raise_error(L, "libcurl plugin: curl_easy_init failed");
        }
        struct curl_slist* headers = NULL;
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, mem_write_cb);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &bodySink);
        curl_easy_setopt(curl, CURLOPT_HEADERFUNCTION, final_header_cb);
        curl_easy_setopt(curl, CURLOPT_HEADERDATA, &hdrSink);
        int parsedAttempts = 1;
        apply_common_opts(curl, api, L, 2, &headers, &bodySink.max_bytes, &parsedAttempts);
        if (attempt == 1) {
            /* Default 1 attempt for explicit requests unless caller specifies `opts.attempts`. */
            attempts = (api->gettop(L) >= 2 && api->type(L, 2) == 5) ? parsedAttempts : 1;
            if (api->gettop(L) >= 2 && api->type(L, 2) == 5) {
                api->getfield(L, 2, "attempts");
                if (api->type(L, -1) != 3) attempts = 1;
                api->settop(L, -2);
            }
        }

        res = curl_easy_perform(curl);
        httpCode = 0;
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &httpCode);
        if (headers) curl_slist_free_all(headers);
        curl_easy_cleanup(curl);

        if (res == CURLE_OK && !bodySink.overflow) break;
        if (bodySink.overflow || api_is_interrupted(api) || !is_transient_error(res, httpCode)) break;
        if (attempt < attempts) sleep_ms_interruptible(api, 250 * attempt);
    }

    if (res != CURLE_OK || bodySink.overflow) {
        free(bodySink.data);
        free(hdrSink.data);
        char msg[512];
        if (bodySink.overflow) {
            snprintf(msg, sizeof(msg), "libcurl request exceeded max_bytes quota");
        } else {
            snprintf(msg, sizeof(msg), "libcurl request failed (%s)", curl_easy_strerror(res));
        }
        return api->raise_error(L, msg);
    }

    api->createtable(L, 0, 3);
    api->pushinteger(L, (int64_t)httpCode);
    api->setfield(L, -2, "status");
    api->pushlstring(L, bodySink.data ? bodySink.data : "", bodySink.len);
    api->setfield(L, -2, "body");
    api->pushlstring(L, hdrSink.data ? hdrSink.data : "", hdrSink.len);
    api->setfield(L, -2, "raw_headers");
    free(bodySink.data);
    free(hdrSink.data);
    return 1;
}

/* Pure TCP reachability probe (`CURLOPT_CONNECT_ONLY`) — works for both HTTP & SOCKS5 proxies! */
static int do_proxy_probe(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    if (!api) return 0;

    const char* host = api->checklstring(L, 1, NULL);
    int64_t port = api->checkinteger(L, 2);
    int64_t timeoutSec = 2;
    if (api->gettop(L) >= 3 && api->type(L, 3) == 3) {
        int64_t t = api->tointeger(L, 3);
        if (t > 0) timeoutSec = t;
    }

    char probeUrl[512];
    int needBrackets = (host[0] != '[' && strchr(host, ':') != NULL);
    if (needBrackets) {
        snprintf(probeUrl, sizeof(probeUrl), "http://[%s]:%lld/", host, (long long)port);
    } else {
        snprintf(probeUrl, sizeof(probeUrl), "http://%s:%lld/", host, (long long)port);
    }

    CURL* curl = curl_easy_init();
    if (!curl) {
        api->createtable(L, 0, 2);
        api->pushboolean(L, 0);
        api->setfield(L, -2, "ok");
        api->pushstring(L, "curl_easy_init failed");
        api->setfield(L, -2, "reason");
        return 1;
    }

    curl_easy_setopt(curl, CURLOPT_URL, probeUrl);
    curl_easy_setopt(curl, CURLOPT_CONNECT_ONLY, 1L);
    curl_easy_setopt(curl, CURLOPT_PROXY, "");
    curl_easy_setopt(curl, CURLOPT_NOPROXY, "*");
    curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, (long)timeoutSec);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, (long)(timeoutSec + 1));
    curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(curl, CURLOPT_NOPROGRESS, 0L);
    curl_easy_setopt(curl, CURLOPT_XFERINFOFUNCTION, progress_cb);
    curl_easy_setopt(curl, CURLOPT_XFERINFODATA, (void*)api);

    CURLcode res = curl_easy_perform(curl);
    curl_easy_cleanup(curl);

    api->createtable(L, 0, 2);
    api->pushboolean(L, res == CURLE_OK ? 1 : 0);
    api->setfield(L, -2, "ok");
    if (res == CURLE_OK) {
        api->pushstring(L, "TCP proxy listener reachable");
    } else {
        char reason[256];
        snprintf(reason, sizeof(reason), "proxy unreachable (%s)", curl_easy_strerror(res));
        api->pushstring(L, reason);
    }
    api->setfield(L, -2, "reason");
    return 1;
}

int gcpkg_plugin_entry(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    const size_t minV1Size = offsetof(gcpkg_plugin_api_t, raise_error) + sizeof(api->raise_error);
    if (!api || api->abi_version != GCPKG_PLUGIN_ABI_MAJOR || api->struct_size < minV1Size) {
        return 0;
    }
    g_api = api;
    ensure_curl_global();
    api->createtable(L, 0, 4);
    api->pushcclosure(L, do_download, 0);
    api->setfield(L, -2, "download");
    api->pushcclosure(L, do_request, 0);
    api->setfield(L, -2, "request");
    api->pushcclosure(L, do_proxy_probe, 0);
    api->setfield(L, -2, "proxy_probe");
    api->pushstring(L, "libcurl");
    api->setfield(L, -2, "name");
    return 1;
}
