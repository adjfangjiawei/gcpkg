#include "PluginABI.h"
#include <curl/curl.h>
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

static int progress_cb(void* clientp, curl_off_t dltotal, curl_off_t dlnow,
                       curl_off_t ultotal, curl_off_t ulnow) {
    (void)dltotal; (void)dlnow; (void)ultotal; (void)ulnow;
    const gcpkg_plugin_api_t* api = (const gcpkg_plugin_api_t*)clientp;
    if (api && api->abi_minor >= 1 && api->is_interrupted && api->is_interrupted()) {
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
                              int optsIdx, struct curl_slist** outHeaders, uint64_t* outMaxBytes) {
    const char* proxyUrl = NULL;
    const char* noProxy = NULL;
    const char* caFile = NULL;
    const char* method = NULL;
    int64_t timeoutSec = 300;
    int64_t connectTimeout = 20;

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

    curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
    curl_easy_setopt(curl, CURLOPT_MAXREDIRS, 10L);
    curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, (long)connectTimeout);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, (long)timeoutSec);
    curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(curl, CURLOPT_SSL_VERIFYPEER, 1L);
    curl_easy_setopt(curl, CURLOPT_SSL_VERIFYHOST, 2L);
    curl_easy_setopt(curl, CURLOPT_USERAGENT, "gcpkg-libcurl/1.0");
    if (method && method[0] != '\0') {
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
    if (proxyUrl && proxyUrl[0] != '\0') curl_easy_setopt(curl, CURLOPT_PROXY, proxyUrl);
    if (noProxy && noProxy[0] != '\0') curl_easy_setopt(curl, CURLOPT_NOPROXY, noProxy);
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
    apply_common_opts(curl, api, L, 3, &headers, &sink.max_bytes);

    CURLcode res = curl_easy_perform(curl);
    long httpCode = 0;
    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &httpCode);
    if (headers) curl_slist_free_all(headers);
    curl_easy_cleanup(curl);
    fclose(fp);

    if (res != CURLE_OK || sink.overflow) {
        remove(partPath);
        free(partPath);
        char msg[512];
        if (sink.overflow) {
            snprintf(msg, sizeof(msg), "libcurl download exceeded max_bytes quota");
        } else {
            snprintf(msg, sizeof(msg), "libcurl download failed (%s, HTTP %ld)",
                     curl_easy_strerror(res), httpCode);
        }
        return api->raise_error(L, msg);
    }

#ifdef _WIN32
    remove(dst);
#endif
    if (rename(partPath, dst) != 0) {
        remove(partPath);
        free(partPath);
        return api->raise_error(L, "libcurl plugin: atomic rename failed");
    }
    free(partPath);
    api->pushstring(L, dst);
    return 1;
}

static int do_request(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    if (!api) return 0;

    const char* url = api->checklstring(L, 1, NULL);
    CURL* curl = curl_easy_init();
    if (!curl) return api->raise_error(L, "libcurl plugin: curl_easy_init failed");

    struct curl_slist* headers = NULL;
    mem_sink_t bodySink = { NULL, 0, 0, 64ULL * 1024ULL * 1024ULL, 0 };
    mem_sink_t hdrSink = { NULL, 0, 0, 256ULL * 1024ULL, 0 };
    curl_easy_setopt(curl, CURLOPT_URL, url);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, mem_write_cb);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &bodySink);
    curl_easy_setopt(curl, CURLOPT_HEADERFUNCTION, mem_write_cb);
    curl_easy_setopt(curl, CURLOPT_HEADERDATA, &hdrSink);
    apply_common_opts(curl, api, L, 2, &headers, &bodySink.max_bytes);

    CURLcode res = curl_easy_perform(curl);
    long httpCode = 0;
    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &httpCode);
    if (headers) curl_slist_free_all(headers);
    curl_easy_cleanup(curl);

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

int gcpkg_plugin_entry(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    if (!api || api->abi_version != GCPKG_PLUGIN_ABI_MAJOR) return 0;
    g_api = api;
    ensure_curl_global();
    api->createtable(L, 0, 3);
    api->pushcclosure(L, do_download, 0);
    api->setfield(L, -2, "download");
    api->pushcclosure(L, do_request, 0);
    api->setfield(L, -2, "request");
    api->pushstring(L, "libcurl");
    api->setfield(L, -2, "name");
    return 1;
}
