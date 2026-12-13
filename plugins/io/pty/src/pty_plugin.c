/*
 * gcpkg Native PTY Plugin (`plugins/io/pty`) -- POSIX openpty / Windows ConPTY.
 * Implements `gcpkg_vtable` ABI (`PluginABI.h`) so PTY stays 100% outside the C++ microkernel.
 */
#include "PluginABI.h"
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#  ifndef WIN32_LEAN_AND_MEAN
#    define WIN32_LEAN_AND_MEAN
#  endif
#  include <windows.h>
#  define PTY_EXPORT __declspec(dllexport)
typedef struct {
    HPCON hpc;
    HANDLE hPipeIn;
    HANDLE hPipeOut;
    HANDLE hProc;
    int alive;
} PtySlot;
#else
#  include <errno.h>
#  include <fcntl.h>
#  include <poll.h>
#  include <signal.h>
#  include <sys/ioctl.h>
#  include <sys/wait.h>
#  include <unistd.h>
#  if defined(__APPLE__) || defined(__FreeBSD__)
#    include <util.h>
#  else
#    include <pty.h>
#  endif
#  define PTY_EXPORT __attribute__((visibility("default")))
typedef struct {
    int master_fd;
    pid_t pid;
    int alive;
} PtySlot;
#endif

#define MAX_PTY_SLOTS 64
static PtySlot g_slots[MAX_PTY_SLOTS];
static const gcpkg_plugin_api_t* g_api = NULL;

static int alloc_slot(void) {
    for (int i = 0; i < MAX_PTY_SLOTS; ++i) {
        if (!g_slots[i].alive) {
            memset(&g_slots[i], 0, sizeof(PtySlot));
            g_slots[i].alive = 1;
            return i + 1;
        }
    }
    return -1;
}

static PtySlot* get_slot(int id) {
    if (id < 1 || id > MAX_PTY_SLOTS) return NULL;
    if (!g_slots[id - 1].alive) return NULL;
    return &g_slots[id - 1];
}

static int l_pty_open(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    if (!api) return 0;
    int cols = (api->gettop(L) >= 2 && api->tointeger(L, 2) > 0) ? (int)api->tointeger(L, 2) : 120;
    int rows = (api->gettop(L) >= 3 && api->tointeger(L, 3) > 0) ? (int)api->tointeger(L, 3) : 40;
    const char* cwd = (api->gettop(L) >= 4) ? api->tolstring(L, 4, NULL) : NULL;

    int id = alloc_slot();
    if (id < 0) return api->raise_error(L, "io/pty: too many open PTY sessions");
    PtySlot* s = &g_slots[id - 1];

#ifdef _WIN32
    (void)cwd;
    HANDLE inR = NULL, inW = NULL, outR = NULL, outW = NULL;
    if (!CreatePipe(&inR, &inW, NULL, 0) || !CreatePipe(&outR, &outW, NULL, 0)) {
        s->alive = 0;
        return api->raise_error(L, "io/pty: CreatePipe failed");
    }
    COORD sz = { (SHORT)cols, (SHORT)rows };
    HRESULT hr = CreatePseudoConsole(sz, inR, outW, 0, &s->hpc);
    CloseHandle(inR);
    CloseHandle(outW);
    if (FAILED(hr)) {
        CloseHandle(inW);
        CloseHandle(outR);
        s->alive = 0;
        return api->raise_error(L, "io/pty: CreatePseudoConsole failed");
    }
    s->hPipeIn = inW;
    s->hPipeOut = outR;
    s->hProc = NULL;
    api->pushinteger(L, id);
    return 1;
#else
    size_t argc = api->rawlen(L, 1);
    if (argc == 0 || argc > 255) {
        s->alive = 0;
        return api->raise_error(L, "io/pty: argv must be a non-empty array");
    }
    char* argv_buf[256];
    for (size_t i = 0; i < argc; ++i) {
        api->rawgeti(L, 1, (int64_t)(i + 1));
        const char* item = api->tolstring(L, -1, NULL);
        argv_buf[i] = item ? strdup(item) : strdup("");
        api->settop(L, -2);
    }
    argv_buf[argc] = NULL;

    struct winsize ws;
    memset(&ws, 0, sizeof(ws));
    ws.ws_col = (unsigned short)cols;
    ws.ws_row = (unsigned short)rows;

    int master = -1, slave = -1;
    if (openpty(&master, &slave, NULL, NULL, &ws) != 0) {
        for (size_t i = 0; i < argc; ++i) free(argv_buf[i]);
        s->alive = 0;
        return api->raise_error(L, "io/pty: openpty() failed");
    }

    pid_t pid = fork();
    if (pid < 0) {
        close(master);
        close(slave);
        for (size_t i = 0; i < argc; ++i) free(argv_buf[i]);
        s->alive = 0;
        return api->raise_error(L, "io/pty: fork() failed");
    }
    if (pid == 0) {
        close(master);
        setsid();
        ioctl(slave, TIOCSCTTY, 0);
        dup2(slave, STDIN_FILENO);
        dup2(slave, STDOUT_FILENO);
        dup2(slave, STDERR_FILENO);
        if (slave > STDERR_FILENO) close(slave);
        if (cwd && cwd[0] != '\0') (void)chdir(cwd);
        execvp(argv_buf[0], argv_buf);
        _exit(127);
    }

    close(slave);
    for (size_t i = 0; i < argc; ++i) free(argv_buf[i]);
    int fl = fcntl(master, F_GETFL, 0);
    if (fl >= 0) fcntl(master, F_SETFL, fl | O_NONBLOCK);
    s->master_fd = master;
    s->pid = pid;
    api->pushinteger(L, id);
    return 1;
#endif
}

static int l_pty_read(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    PtySlot* s = get_slot((int)api->checkinteger(L, 1));
    int timeoutMs = (api->gettop(L) >= 2) ? (int)api->tointeger(L, 2) : 50;
    if (!s) { api->pushnil(L); return 1; }
#ifdef _WIN32
    (void)timeoutMs;
    DWORD avail = 0;
    if (!PeekNamedPipe(s->hPipeOut, NULL, 0, NULL, &avail, NULL) || avail == 0) {
        api->pushlstring(L, "", 0);
        return 1;
    }
    char buf[4096];
    DWORD nread = 0;
    if (ReadFile(s->hPipeOut, buf, sizeof(buf), &nread, NULL) && nread > 0) {
        api->pushlstring(L, buf, (size_t)nread);
    } else {
        api->pushlstring(L, "", 0);
    }
    return 1;
#else
    struct pollfd pfd;
    pfd.fd = s->master_fd;
    pfd.events = POLLIN;
    pfd.revents = 0;
    int pr = poll(&pfd, 1, timeoutMs);
    if (pr <= 0) {
        api->pushlstring(L, "", 0);
        return 1;
    }
    char buf[4096];
    ssize_t n = read(s->master_fd, buf, sizeof(buf));
    if (n > 0) {
        api->pushlstring(L, buf, (size_t)n);
    } else if (n == 0 || (n < 0 && errno != EAGAIN && errno != EWOULDBLOCK)) {
        api->pushnil(L);
    } else {
        api->pushlstring(L, "", 0);
    }
    return 1;
#endif
}

static int l_pty_write(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    PtySlot* s = get_slot((int)api->checkinteger(L, 1));
    size_t len = 0;
    const char* data = api->checklstring(L, 2, &len);
    if (!s) { api->pushinteger(L, 0); return 1; }
#ifdef _WIN32
    DWORD written = 0;
    WriteFile(s->hPipeIn, data, (DWORD)len, &written, NULL);
    api->pushinteger(L, (int64_t)written);
    return 1;
#else
    ssize_t n = write(s->master_fd, data, len);
    api->pushinteger(L, n > 0 ? (int64_t)n : 0);
    return 1;
#endif
}

static int l_pty_resize(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    PtySlot* s = get_slot((int)api->checkinteger(L, 1));
    int cols = (int)api->checkinteger(L, 2);
    int rows = (int)api->checkinteger(L, 3);
    if (!s) { api->pushboolean(L, 0); return 1; }
#ifdef _WIN32
    COORD sz = { (SHORT)cols, (SHORT)rows };
    api->pushboolean(L, SUCCEEDED(ResizePseudoConsole(s->hpc, sz)) ? 1 : 0);
    return 1;
#else
    struct winsize ws;
    memset(&ws, 0, sizeof(ws));
    ws.ws_col = (unsigned short)cols;
    ws.ws_row = (unsigned short)rows;
    api->pushboolean(L, ioctl(s->master_fd, TIOCSWINSZ, &ws) == 0 ? 1 : 0);
    return 1;
#endif
}

static int l_pty_close(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    PtySlot* s = get_slot((int)api->checkinteger(L, 1));
    if (!s) { api->pushboolean(L, 0); return 1; }
#ifdef _WIN32
    if (s->hpc) ClosePseudoConsole(s->hpc);
    if (s->hPipeIn) CloseHandle(s->hPipeIn);
    if (s->hPipeOut) CloseHandle(s->hPipeOut);
    if (s->hProc) { TerminateProcess(s->hProc, 1); CloseHandle(s->hProc); }
#else
    if (s->master_fd >= 0) close(s->master_fd);
    if (s->pid > 0) {
        kill(-s->pid, SIGTERM);
        int st = 0;
        waitpid(s->pid, &st, WNOHANG);
    }
#endif
    s->alive = 0;
    api->pushboolean(L, 1);
    return 1;
}

PTY_EXPORT int gcpkg_plugin_init_pty(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    if (!api || api->abi_version != GCPKG_PLUGIN_ABI_MAJOR) return 0;
    g_api = api;
    api->createtable(L, 0, 5);
    api->pushcclosure(L, l_pty_open, 0); api->setfield(L, -2, "open");
    api->pushcclosure(L, l_pty_read, 0); api->setfield(L, -2, "read");
    api->pushcclosure(L, l_pty_write, 0); api->setfield(L, -2, "write");
    api->pushcclosure(L, l_pty_resize, 0); api->setfield(L, -2, "resize");
    api->pushcclosure(L, l_pty_close, 0); api->setfield(L, -2, "close");
    return 1;
}
