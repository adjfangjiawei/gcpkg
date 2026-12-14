-- Shared atomic port factory for libevent (2.1.x .. 2.2.x).
--
-- Supported upstream version range: 2.1.8 .. 2.2.99 (default 2.1.12).
-- Design principles:
--   1. True atomic compilation:
--      - `libevent/core` compiles ONLY `SRC_CORE` + platform I/O backends and
--        owns the canonical `include/ev*.h` + `include/event2/*.h` + generated
--        `include/event2/event-config.h`.
--      - `libevent/extra` compiles ONLY `SRC_EXTRA` (4 files: event_tagging,
--        http, evdns, evrpc) against imported `libevent::core`.
--      - `libevent/pthreads` compiles ONLY `evthread_pthread.c` (1 file)
--        against imported `libevent::core` + `Threads::Threads`.
--      - `libevent/openssl` compiles ONLY `bufferevent_openssl.c` (1 file)
--        against imported `libevent::core` + OpenSSL, and owns
--        `include/event2/bufferevent_ssl.h`.
--      - Zero full-repo rebuilds, zero `post_install` `rm` hacks.
--   2. Upstream fidelity: dynamically parses version (`VersionViaGit.cmake`),
--      ABI libversion (`CURRENT`/`REVISION`/`AGE`/`RELEASE`), and source lists
--      (`SRC_CORE`, `SRC_EXTRA`) from upstream CMake files; reproduces exact
--      upstream SONAME (`libevent_<mod>-2.1.so.7` + `libevent_<mod>.so`
--      symlink), `libevent::*` CMake targets, `GLOBAL PROPERTY` guards,
--      pkg-config `.pc` files, and relocatable `$ORIGIN` RPATHs.
--   3. Pure C ABI (`abi_surface = "c"`).
--   4. Multi-build-mode & multi-channel: `[cmake]` (default), `[cc]`
--      (zero-CMake Clang+LLD), `[static]`/`[shared]`, and pluggable install
--      channel ports (`[system]`, `[apt]`, `[dnf]`, `[brew]`, `[pacman]`,
--      `[vcpkg]`).

local fs = nil -- bound lazily from ctx.fs inside build/hooks
local util = require("gcpkg.util")

local M = {}

local function _lazy_recipe(ctx) return ctx.use("plugins/recipe") end
local function _lazy_atomic(ctx) return ctx.use("plugins/recipe").atomic end
local function _lazy_tc(ctx) return ctx.use("plugins/toolchain/c-toolchain") end
local function _lazy_cc(ctx) return ctx.use("plugins/systems/cc") end
local function _lazy_profile(ctx)
    if ctx and ctx.has and ctx.has("plugins/toolchain/c-toolchain") then
        return ctx.use("plugins/toolchain/c-toolchain").target_profile(ctx.target_facts)
    end
    return (ctx and ctx.target_facts) or {}
end
local function _handle_channel_mode(ctx)
    if ctx and ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
        local ch = ctx.use(ctx.mode_def.channel.provider)
        local fn = ch.install or ch.install_pkg
        return fn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
    end
    return nil
end

M.CHANNEL_PACKAGES = {
    apt = "libevent-dev",
    dnf = "libevent-devel",
    brew = "libevent",
    pacman = "libevent",
    apk = "libevent-dev",
    zypper = "libevent-devel",
    vcpkg = "libevent",
}

local function check_ver_range(ctx, ver)
    local lo, hi = tostring(ctx.version_range or ""):match("^(.-)%.%.(.+)$")
    if lo and hi and lo ~= "" and hi ~= "" then
        _lazy_atomic(ctx).check_version_range(ctx.name, ver, lo, hi)
    end
end

local function cmake_escape(p)
    return tostring(p):gsub("\\", "/")
end

-- Extract upstream version, ABI SOVERSION tuple, and SRC_CORE / SRC_EXTRA
-- dynamically from upstream CMakeLists.txt + cmake/VersionViaGit.cmake.
local function read_upstream_meta(ctx, portName)
    local cm = fs.read(util.join(ctx.src, "CMakeLists.txt")) or ""
    local vgit = fs.read(util.join(ctx.src, "cmake", "VersionViaGit.cmake")) or ""

    local maj = vgit:match("EVENT_GIT___VERSION_MAJOR%s+(%d+)") or "2"
    local min = vgit:match("EVENT_GIT___VERSION_MINOR%s+(%d+)") or "1"
    local pat = vgit:match("EVENT_GIT___VERSION_PATCH%s+(%d+)") or "12"
    local stage = vgit:match('EVENT_GIT___VERSION_STAGE%s+"([^"]+)"') or "stable"
    local ver = string.format("%s.%s.%s", maj, min, pat)
    if not ver:match("^%d+%.%d+%.%d+$") then
        ver = assert(ctx.version, portName .. ": missing version in features.yaml")
    end
    check_ver_range(ctx, ver)

    local numericVer = cm:match("set%(%s*EVENT_NUMERIC_VERSION%s+(0x%x+)%s*%)") or "0x02010c00"
    local abiCur = tonumber(cm:match("set%(%s*EVENT_ABI_LIBVERSION_CURRENT%s+(%d+)%s*%)")) or 7
    local abiRev = tonumber(cm:match("set%(%s*EVENT_ABI_LIBVERSION_REVISION%s+(%d+)%s*%)")) or 1
    local abiAge = tonumber(cm:match("set%(%s*EVENT_ABI_LIBVERSION_AGE%s+(%d+)%s*%)")) or 0
    local pkgRel = cm:match("set%(%s*EVENT_PACKAGE_RELEASE%s+([%d%.]+)%s*%)") or (maj .. "." .. min)
    local curMinusAge = abiCur - abiAge
    local soVersion = string.format("%d.%d.%d", curMinusAge, abiAge, abiRev)
    local soSover = tostring(curMinusAge)

    local function parse_src(varName, fallback)
        local block = cm:match("set%s*%(%s*" .. varName .. "%s+(.-)%)")
        if not block then return fallback end
        local list = {}
        for tok in block:gsub("#[^\r\n]*", ""):gmatch("%S+") do
            tok = tok:gsub('^"(.*)"$', "%1")
            if tok:match("%.c$") then list[#list + 1] = tok end
        end
        return (#list > 0) and list or fallback
    end

    return {
        version = ver,
        major = maj,
        minor = min,
        patch = pat,
        stage = stage,
        full_version = ver .. "-" .. stage,
        numeric_version = numericVer,
        pkg_release = pkgRel,
        so_version = soVersion,
        so_sover = soSover,
        src_core = parse_src("SRC_CORE", {
            "buffer.c", "bufferevent.c", "bufferevent_filter.c", "bufferevent_pair.c",
            "bufferevent_ratelim.c", "bufferevent_sock.c", "event.c", "evmap.c",
            "evthread.c", "evutil.c", "evutil_rand.c", "evutil_time.c",
            "listener.c", "log.c", "signal.c", "strlcpy.c",
        }),
        src_extra = parse_src("SRC_EXTRA", {
            "event_tagging.c", "http.c", "evdns.c", "evrpc.c",
        }),
    }
end

-- Patch evutil_rand.c for glibc >= 2.36 where <stdlib.h> declares arc4random/arc4random_buf.
local function patch_glibc_arc4random(srcDir)
    local evr = util.join(srcDir, "evutil_rand.c")
    local text = fs.read(evr)
    if not text then return end
    text = text:gsub("/%* GCPKG_GLIBC_ARC4RANDOM %*/.-#endif\r?\n#endif\r?\n#endif\r?\n", "")
    if not text:find("GCPKG_GLIBC_ARC4RANDOM_V2", 1, true) then
        local guard = [[
/* GCPKG_GLIBC_ARC4RANDOM_V2 */
#include <stdlib.h>
#if defined(__GLIBC__) && (__GLIBC__ > 2 || (__GLIBC__ == 2 && __GLIBC_MINOR__ >= 36))
#ifndef EVENT__HAVE_ARC4RANDOM
#define EVENT__HAVE_ARC4RANDOM 1
#endif
#ifndef EVENT__HAVE_ARC4RANDOM_BUF
#define EVENT__HAVE_ARC4RANDOM_BUF 1
#endif
#endif
]]
        text = text:gsub('(#include%s+"event2/event%-config%.h")', "%1\n" .. guard, 1)
        fs.write(evr, text)
    end
end

-- Collect installed atomic libevent dependencies from ctx.dependencies / ctx.all_dependencies.
local function collect_ev_deps(depList)
    local out = {}
    local seen = {}
    for _, dep in ipairs(depList or {}) do
        local mod = tostring(dep.name or ""):match("^libevent/([%w_%-]+)$")
        if mod and not seen[mod] and dep.prefix then
            seen[mod] = true
            local pkg = "Libevent_" .. mod
            out[#out + 1] = {
                mod = mod,
                pkg = pkg,
                prefix = dep.prefix,
                key = util.basename(dep.prefix),
                cfg_dir = util.join(dep.prefix, "lib", "cmake", pkg),
            }
        end
    end
    return out
end

-- Install libevent via an OS or foreign install-channel port (scope=system).
local function install_via_channel(ctx, mod, libName, chName)
    if chName == "vcpkg" then
        local m = channels.resolve("vcpkg", M.CHANNEL_PACKAGES.vcpkg, {
            store = ctx.store, ports = ctx.ports, log = ctx.log, env = ctx.env,
        })
        return {
            scope = "system",
            system_effects = { "vcpkg:" .. M.CHANNEL_PACKAGES.vcpkg },
            includes = m.includes or {},
            libdirs = m.libdirs or {},
            libs = m.libs or { libName },
            link_flags = m.link_flags or {},
            binaries = {},
        }
    end
    local res = channels.install_pkg(chName, M.CHANNEL_PACKAGES, {
        store = ctx.store, roots = ctx.ports, ctx = ctx,
        exec = ctx.exec, log = ctx.log, env = ctx.env,
    })
    local pfx = res.prefix
    return {
        scope = "system",
        system_effects = res.system_effects or { tostring(chName) .. ":" .. tostring(res.package or "libevent") },
        includes = res.includes or ((mod == "core" and pfx) and { util.join(pfx, "include") } or {}),
        libdirs = res.libdirs or (pfx and { util.join(pfx, "lib") } or {}),
        libs = { libName },
        link_flags = mod == "pthreads" and { "-lpthread" } or {},
        binaries = {},
    }
end

-- Render a CMake configure_file template (.cmake) directly in Lua using a value table.
local function render_cmake_template(inPath, outPath, vars)
    local txt = assert(fs.read(inPath), "missing template " .. inPath)
    local outLines = {}
    for line in (txt .. "\n"):gmatch("(.-)\n") do
        local cmVar, cmVal = line:match("^%s*#cmakedefine%s+([%w_]+)%s*(.*)$")
        if cmVar then
            local v = vars[cmVar]
            if v and v ~= false and v ~= 0 and v ~= "" and v ~= "0" then
                local suffix = (cmVal and cmVal ~= "") and (" " .. cmVal) or ""
                outLines[#outLines + 1] = "#define " .. cmVar .. suffix
            else
                outLines[#outLines + 1] = "/* #undef " .. cmVar .. " */"
            end
        else
            local replaced = line:gsub("@([%w_]+)@", function(k)
                local v = vars[k]
                if v == nil then return "0" end
                return tostring(v)
            end)
            outLines[#outLines + 1] = replaced
        end
    end
    fs.mkdirs(util.dirname(outPath))
    fs.write(outPath, table.concat(outLines, "\n"))
end

-- Build the complete platform facts table for event-config.h from gcpkg.triplet.
local function build_config_vars(ctx, meta)
    local tf = _lazy_profile(ctx)
    local hdr = tf.headers or {}
    local fn = tf.functions or {}
    local sym = tf.defined or {}
    local tp = tf.types or {}
    local mem = tf.members or {}
    local defs = (ctx.options and ctx.options.defines) or {}

    local function has_h(name) return tonumber(hdr[name]) == 1 or tostring(hdr[name]) == "1" end
    local function has_f(name) return tonumber(fn[name]) == 1 or tostring(fn[name]) == "1" end
    local function has_s(name) return tonumber(sym[name]) == 1 or tostring(sym[name]) == "1" end
    local function type_sz(name, fb)
        local v = tonumber(tp[name])
        return (v and v > 0) and v or fb
    end
    local function has_t(name) return (tonumber(tp[name]) or 0) > 0 end
    local function has_m(name) return tonumber(mem[name]) == 1 or tostring(mem[name]) == "1" end
    local function opt_on(key)
        local v = tostring(defs[key] or ""):upper()
        return v == "ON" or v == "TRUE" or v == "1"
    end

    local vars = {
        EVENT_NUMERIC_VERSION = meta.numeric_version,
        EVENT_PACKAGE_VERSION = meta.version,
        EVENT_VERSION_MAJOR = meta.major,
        EVENT_VERSION_MINOR = meta.minor,
        EVENT_VERSION_PATCH = meta.patch,
        EVENT_VERSION = meta.full_version,

        EVENT__DISABLE_DEBUG_MODE = opt_on("EVENT__DISABLE_DEBUG_MODE"),
        EVENT__DISABLE_MM_REPLACEMENT = opt_on("EVENT__DISABLE_MM_REPLACEMENT"),
        EVENT__DISABLE_THREAD_SUPPORT = opt_on("EVENT__DISABLE_THREAD_SUPPORT"),

        EVENT__HAVE_OPENSSL = true,
        EVENT__HAVE_PTHREADS = (not opt_on("EVENT__DISABLE_THREAD_SUPPORT")) and has_h("pthread.h"),
        EVENT__HAVE_DECL_CTL_KERN = has_s("CTL_KERN") and 1 or 0,
        EVENT__HAVE_DECL_KERN_ARND = has_s("KERN_ARND") and 1 or 0,

        EVENT__HAVE_ACCEPT4 = has_f("accept4"),
        EVENT__HAVE_ARC4RANDOM = has_f("arc4random"),
        EVENT__HAVE_ARC4RANDOM_BUF = has_f("arc4random_buf"),
        EVENT__HAVE_ARC4RANDOM_ADDRANDOM = has_f("arc4random_addrandom"),
        EVENT__HAVE_CLOCK_GETTIME = (not opt_on("EVENT__DISABLE_CLOCK_GETTIME")) and has_f("clock_gettime"),
        EVENT__DNS_USE_CPU_CLOCK_FOR_ID = (not opt_on("EVENT__DISABLE_CLOCK_GETTIME")) and has_f("clock_gettime"),
        EVENT__HAVE_GETRANDOM = has_f("getrandom"),
        EVENT__HAVE_DEVPOLL = has_h("sys/devpoll.h"),
        EVENT__HAVE_EPOLL = has_f("epoll_create") or has_h("sys/epoll.h"),
        EVENT__HAVE_EPOLL_CREATE1 = has_f("epoll_create1") or has_h("sys/epoll.h"),
        EVENT__HAVE_EPOLL_CTL = has_f("epoll_ctl") or has_h("sys/epoll.h"),
        EVENT__HAVE_EVENTFD = has_f("eventfd") or has_h("sys/eventfd.h"),
        EVENT__HAVE_EVENT_PORTS = has_h("port.h") and has_f("port_create"),
        EVENT__HAVE_FCNTL = has_f("fcntl") or has_h("fcntl.h"),
        EVENT__HAVE_GETADDRINFO = has_f("getaddrinfo") or has_h("netdb.h"),
        EVENT__HAVE_GETEGID = has_f("getegid") or has_h("unistd.h"),
        EVENT__HAVE_GETEUID = has_f("geteuid") or has_h("unistd.h"),
        EVENT__HAVE_GETHOSTBYNAME_R = has_f("gethostbyname_r") or has_h("netdb.h"),
        EVENT__HAVE_GETHOSTBYNAME_R_6_ARG = has_h("netdb.h") and ctx.os == "linux",
        EVENT__HAVE_GETIFADDRS = has_f("getifaddrs") or has_h("ifaddrs.h"),
        EVENT__HAVE_GETNAMEINFO = has_f("getnameinfo") or has_h("netdb.h"),
        EVENT__HAVE_GETPROTOBYNUMBER = has_f("getprotobynumber") or has_h("netdb.h"),
        EVENT__HAVE_GETSERVBYNAME = has_f("getservbyname") or has_h("netdb.h"),
        EVENT__HAVE_GETTIMEOFDAY = has_f("gettimeofday") or has_h("sys/time.h"),
        EVENT__HAVE_INET_NTOP = has_f("inet_ntop") or has_h("arpa/inet.h"),
        EVENT__HAVE_INET_PTON = has_f("inet_pton") or has_h("arpa/inet.h"),
        EVENT__HAVE_ISSETUGID = has_f("issetugid"),
        EVENT__HAVE_KQUEUE = has_f("kqueue") and has_h("sys/event.h"),
        EVENT__HAVE_WORKING_KQUEUE = has_f("kqueue") and has_h("sys/event.h"),
        EVENT__HAVE_MMAP = has_f("mmap") or has_h("sys/mman.h"),
        EVENT__HAVE_NANOSLEEP = has_f("nanosleep") or has_h("time.h"),
        EVENT__HAVE_PIPE = has_f("pipe") or has_h("unistd.h"),
        EVENT__HAVE_PIPE2 = has_f("pipe2") or (ctx.os == "linux"),
        EVENT__HAVE_POLL = has_f("poll") or has_h("poll.h"),
        EVENT__HAVE_PUTENV = has_f("putenv") or has_h("stdlib.h"),
        EVENT__HAVE_SELECT = has_f("select") or has_h("sys/select.h"),
        EVENT__HAVE_SENDFILE = has_f("sendfile") or has_h("sys/sendfile.h"),
        EVENT__HAVE_SETENV = has_f("setenv") or has_h("stdlib.h"),
        EVENT__HAVE_SETFD = has_s("F_SETFD") or has_h("fcntl.h"),
        EVENT__HAVE_SETRLIMIT = has_f("setrlimit") or has_h("sys/resource.h"),
        EVENT__HAVE_SIGACTION = has_f("sigaction") or has_h("signal.h"),
        EVENT__HAVE_SIGNAL = has_f("signal") or has_h("signal.h"),
        EVENT__HAVE_SPLICE = has_f("splice") or (ctx.os == "linux"),
        EVENT__HAVE_STRLCPY = has_f("strlcpy"),
        EVENT__HAVE_STRSEP = has_f("strsep") or has_h("string.h"),
        EVENT__HAVE_STRTOK_R = has_f("strtok_r") or has_h("string.h"),
        EVENT__HAVE_STRTOLL = has_f("strtoll") or has_h("stdlib.h"),
        EVENT__HAVE_SYSCTL = has_f("sysctl") and (ctx.os ~= "linux"),
        EVENT__HAVE_TAILQFOREACH = has_s("TAILQ_FOREACH") or has_h("sys/queue.h"),
        EVENT__HAVE_TIMERADD = has_s("timeradd") or has_h("sys/time.h"),
        EVENT__HAVE_TIMERCLEAR = has_s("timerclear") or has_h("sys/time.h"),
        EVENT__HAVE_TIMERCMP = has_s("timercmp") or has_h("sys/time.h"),
        EVENT__HAVE_TIMERFD_CREATE = has_f("timerfd_create") or has_h("sys/timerfd.h"),
        EVENT__HAVE_TIMERISSET = has_s("timerisset") or has_h("sys/time.h"),
        EVENT__HAVE_UMASK = has_f("umask") or has_h("sys/stat.h"),
        EVENT__HAVE_UNSETENV = has_f("unsetenv") or has_h("stdlib.h"),
        EVENT__HAVE_USLEEP = has_f("usleep") or has_h("unistd.h"),
        EVENT__HAVE_VASPRINTF = has_f("vasprintf") or (ctx.os == "linux"),

        -- Headers
        EVENT__HAVE_ARPA_INET_H = has_h("arpa/inet.h"),
        EVENT__HAVE_DLFCN_H = has_h("dlfcn.h"),
        EVENT__HAVE_ERRNO_H = has_h("errno.h"),
        EVENT__HAVE_FCNTL_H = has_h("fcntl.h"),
        EVENT__HAVE_IFADDRS_H = has_h("ifaddrs.h"),
        EVENT__HAVE_INTTYPES_H = has_h("inttypes.h"),
        EVENT__HAVE_MEMORY_H = has_h("memory.h"),
        EVENT__HAVE_NETDB_H = has_h("netdb.h"),
        EVENT__HAVE_NETINET_IN_H = has_h("netinet/in.h"),
        EVENT__HAVE_NETINET_IN6_H = has_h("netinet/in6.h"),
        EVENT__HAVE_NETINET_TCP_H = has_h("netinet/tcp.h"),
        EVENT__HAVE_POLL_H = has_h("poll.h"),
        EVENT__HAVE_PORT_H = has_h("port.h"),
        EVENT__HAVE_SIGNAL_H = has_h("signal.h"),
        EVENT__HAVE_STDARG_H = has_h("stdarg.h"),
        EVENT__HAVE_STDDEF_H = has_h("stddef.h"),
        EVENT__HAVE_STDINT_H = has_h("stdint.h"),
        EVENT__HAVE_STDLIB_H = has_h("stdlib.h"),
        EVENT__HAVE_STRING_H = has_h("string.h"),
        EVENT__HAVE_SYS_DEVPOLL_H = has_h("sys/devpoll.h"),
        EVENT__HAVE_SYS_EPOLL_H = has_h("sys/epoll.h"),
        EVENT__HAVE_SYS_EVENT_H = has_h("sys/event.h"),
        EVENT__HAVE_SYS_EVENTFD_H = has_h("sys/eventfd.h"),
        EVENT__HAVE_SYS_IOCTL_H = has_h("sys/ioctl.h"),
        EVENT__HAVE_SYS_MMAN_H = has_h("sys/mman.h"),
        EVENT__HAVE_SYS_PARAM_H = has_h("sys/param.h"),
        EVENT__HAVE_SYS_QUEUE_H = has_h("sys/queue.h"),
        EVENT__HAVE_SYS_RANDOM_H = has_h("sys/random.h"),
        EVENT__HAVE_SYS_RESOURCE_H = has_h("sys/resource.h"),
        EVENT__HAVE_SYS_SELECT_H = has_h("sys/select.h"),
        EVENT__HAVE_SYS_SENDFILE_H = has_h("sys/sendfile.h"),
        EVENT__HAVE_SYS_SOCKET_H = has_h("sys/socket.h"),
        EVENT__HAVE_SYS_STAT_H = has_h("sys/stat.h"),
        EVENT__HAVE_SYS_SYSCTL_H = has_h("sys/sysctl.h") and (ctx.os ~= "linux"),
        EVENT__HAVE_SYS_TIME_H = has_h("sys/time.h"),
        EVENT__HAVE_SYS_TIMERFD_H = has_h("sys/timerfd.h"),
        EVENT__HAVE_SYS_TYPES_H = has_h("sys/types.h"),
        EVENT__HAVE_SYS_UIO_H = has_h("sys/uio.h"),
        EVENT__HAVE_SYS_UN_H = has_h("sys/un.h"),
        EVENT__HAVE_SYS_WAIT_H = has_h("sys/wait.h"),
        EVENT__HAVE_TIME_H = has_h("time.h"),
        EVENT__HAVE_UNISTD_H = has_h("unistd.h"),
        EVENT__TIME_WITH_SYS_TIME = has_h("sys/time.h") and has_h("time.h"),

        -- Types & struct members
        EVENT__HAVE_FD_MASK = has_t("fd_mask") or has_h("sys/select.h"),
        EVENT__HAVE_SA_FAMILY_T = has_t("sa_family_t") or has_h("sys/socket.h"),
        EVENT__HAVE_STRUCT_ADDRINFO = has_t("struct addrinfo") or has_h("netdb.h"),
        EVENT__HAVE_STRUCT_IN6_ADDR = has_t("struct in6_addr") or has_h("netinet/in.h"),
        EVENT__HAVE_STRUCT_IN6_ADDR_S6_ADDR16 = has_m("struct in6_addr s6_addr16") or has_h("netinet/in.h"),
        EVENT__HAVE_STRUCT_IN6_ADDR_S6_ADDR32 = has_m("struct in6_addr s6_addr32") or has_h("netinet/in.h"),
        EVENT__HAVE_STRUCT_LINGER = has_t("struct linger") or has_h("sys/socket.h"),
        EVENT__HAVE_STRUCT_SOCKADDR_IN6 = has_t("struct sockaddr_in6") or has_h("netinet/in.h"),
        EVENT__HAVE_STRUCT_SOCKADDR_STORAGE = has_t("struct sockaddr_storage") or has_h("sys/socket.h"),
        EVENT__HAVE_STRUCT_SOCKADDR_STORAGE_SS_FAMILY = has_m("struct sockaddr_storage ss_family") or has_h("sys/socket.h"),
        EVENT__HAVE_STRUCT_SOCKADDR_UN = has_t("struct sockaddr_un") or has_h("sys/un.h"),
        EVENT__HAVE_UINT8_T = true,
        EVENT__HAVE_UINT16_T = true,
        EVENT__HAVE_UINT32_T = true,
        EVENT__HAVE_UINT64_T = true,
        EVENT__HAVE_UINTPTR_T = true,
        EVENT__HAVE___func__ = true,
        EVENT__HAVE___FUNCTION__ = true,

        EVENT__SIZEOF_SHORT = type_sz("short", 2),
        EVENT__SIZEOF_INT = type_sz("int", 4),
        EVENT__SIZEOF_LONG = type_sz("long", 8),
        EVENT__SIZEOF_LONG_LONG = type_sz("long long", 8),
        EVENT__SIZEOF_OFF_T = type_sz("off_t", 8),
        EVENT__SIZEOF_PTHREAD_T = type_sz("pthread_t", 8),
        EVENT__SIZEOF_SIZE_T = type_sz("size_t", 8),
        EVENT__SIZEOF_SSIZE_T = type_sz("ssize_t", 8),
        EVENT__SIZEOF_SOCKLEN_T = type_sz("socklen_t", 4),
        EVENT__SIZEOF_VOID_P = type_sz("void *", 8),
        EVENT__inline = "inline",
        EVENT__size_t = "size_t",
        EVENT__ssize_t = "ssize_t",
        EVENT__socklen_t = "socklen_t",
    }
    return vars
end

-- Determine platform I/O backend sources for libevent/core.
local function core_sources_for_platform(meta, vars)
    local out = {}
    for _, f in ipairs(meta.src_core) do out[#out + 1] = f end
    if vars.EVENT__HAVE_SELECT then out[#out + 1] = "select.c" end
    if vars.EVENT__HAVE_POLL then out[#out + 1] = "poll.c" end
    if vars.EVENT__HAVE_KQUEUE then out[#out + 1] = "kqueue.c" end
    if vars.EVENT__HAVE_DEVPOLL then out[#out + 1] = "devpoll.c" end
    if vars.EVENT__HAVE_EPOLL then out[#out + 1] = "epoll.c" end
    if vars.EVENT__HAVE_EVENT_PORTS then out[#out + 1] = "evport.c" end
    return out
end

-- Zero-CMake direct Clang+LLD build mode (`[cc]` feature).
local function build_via_cc(ctx, opts)
    local mod = opts.mod
    local libName = opts.lib_name
    local portName = ctx.name
    local meta = read_upstream_meta(ctx, portName)
    local vars = build_config_vars(ctx, meta)
    local on = ctx.features and ctx.features.enabled or {}
    local isShared = on["shared"] == true

    if mod == "core" then
        patch_glibc_arc4random(ctx.src)
    end

    local directDeps = collect_ev_deps(ctx.dependencies)
    local allDeps = collect_ev_deps(ctx.all_dependencies)
    local sslDep = (mod == "openssl") and atomic.find_dep(ctx, "openssl") or nil

    local libDir = util.join(ctx.prefix, "lib")
    local incDir = util.join(ctx.prefix, "include")
    local cmakeDir = util.join(libDir, "cmake", "Libevent_" .. mod)
    local genIncDir = util.join(ctx.build_dir, "include")
    fs.mkdirs(libDir)
    fs.mkdirs(incDir)
    fs.mkdirs(cmakeDir)
    fs.mkdirs(util.join(genIncDir, "event2"))

    -- Generate evconfig-private.h (always) and event-config.h (for core).
    render_cmake_template(
        util.join(ctx.src, "evconfig-private.h.cmake"),
        util.join(genIncDir, "evconfig-private.h"),
        { _GNU_SOURCE = (ctx.os == "linux") }
    )

    local incDirs = { genIncDir }
    local srcs = {}
    local linkLibs = {}
    local linkLibDirs = {}
    local ifaceLinks = {}
    local pcReqs = {}
    local pcCflags = ""
    local pcLibsPriv = {}

    if mod == "core" then
        render_cmake_template(
            util.join(ctx.src, "event-config.h.cmake"),
            util.join(genIncDir, "event2", "event-config.h"),
            vars
        )
        -- Install canonical public + compat headers ONCE
        fs.mkdirs(util.join(incDir, "event2"))
        for _, f in ipairs(fs.listdir(util.join(ctx.src, "include")) or {}) do
            if f:match("%.h$") then
                fs.write(util.join(incDir, f), assert(fs.read(util.join(ctx.src, "include", f))))
            end
        end
        for _, f in ipairs(fs.listdir(util.join(ctx.src, "include", "event2")) or {}) do
            if f:match("%.h$") and f ~= "bufferevent_ssl.h" then
                fs.write(util.join(incDir, "event2", f), assert(fs.read(util.join(ctx.src, "include", "event2", f))))
            end
        end
        fs.write(
            util.join(incDir, "event2", "event-config.h"),
            assert(fs.read(util.join(genIncDir, "event2", "event-config.h")))
        )
        incDirs[#incDirs + 1] = util.join(ctx.src, "include")
        incDirs[#incDirs + 1] = ctx.src
        incDirs[#incDirs + 1] = util.join(ctx.src, "compat")
        for _, s in ipairs(core_sources_for_platform(meta, vars)) do
            srcs[#srcs + 1] = util.join(ctx.src, s)
        end
        pcCflags = "-I${includedir}"
    else
        local coreDep = atomic.find_dep(ctx, "libevent/core")
        assert(coreDep and coreDep.prefix, "gcpkg: " .. portName .. "[cc]: missing libevent/core dependency")
        incDirs[#incDirs + 1] = util.join(coreDep.prefix, "include")
        incDirs[#incDirs + 1] = ctx.src
        incDirs[#incDirs + 1] = util.join(ctx.src, "compat")
        incDirs[#incDirs + 1] = util.join(ctx.src, "include")
        linkLibDirs[#linkLibDirs + 1] = util.join(coreDep.prefix, "lib")
        linkLibs[#linkLibs + 1] = "event_core"
        ifaceLinks[#ifaceLinks + 1] = "libevent::core"
        pcReqs[#pcReqs + 1] = "libevent_core"

        if mod == "extra" then
            for _, s in ipairs(meta.src_extra) do
                srcs[#srcs + 1] = util.join(ctx.src, s)
            end
        elseif mod == "pthreads" then
            srcs[#srcs + 1] = util.join(ctx.src, "evthread_pthread.c")
            linkLibs[#linkLibs + 1] = "pthread"
            ifaceLinks[#ifaceLinks + 1] = "Threads::Threads"
            pcLibsPriv[#pcLibsPriv + 1] = "-lpthread"
            pcCflags = "-pthread"
        elseif mod == "openssl" then
            assert(sslDep and sslDep.prefix, "gcpkg: libevent/openssl[cc]: missing openssl dependency")
            incDirs[#incDirs + 1] = util.join(sslDep.prefix, "include")
            linkLibDirs[#linkLibDirs + 1] = util.join(sslDep.prefix, "lib")
            linkLibs[#linkLibs + 1] = "ssl"
            linkLibs[#linkLibs + 1] = "crypto"
            ifaceLinks[#ifaceLinks + 1] = "OpenSSL::SSL"
            ifaceLinks[#ifaceLinks + 1] = "OpenSSL::Crypto"
            pcReqs[#pcReqs + 1] = "openssl"
            pcCflags = "-I${includedir}"
            srcs[#srcs + 1] = util.join(ctx.src, "bufferevent_openssl.c")
            fs.mkdirs(util.join(incDir, "event2"))
            fs.write(
                util.join(incDir, "event2", "bufferevent_ssl.h"),
                assert(fs.read(util.join(ctx.src, "include", "event2", "bufferevent_ssl.h")))
            )
        end
    end

    local cflags = { "-O2", "-fPIC", "-DHAVE_CONFIG_H", "-Wall", "-Wextra", "-Wno-unused-parameter" }
    if ctx.os == "linux" then cflags[#cflags + 1] = "-D_GNU_SOURCE=1" end
    if isShared then
        cflags[#cflags + 1] = "-fvisibility=hidden"
        cflags[#cflags + 1] = "-D" .. libName .. "_shared_EXPORTS"
    end

    local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
    local arBin = (_lazy_tc(ctx).bintool("ar")) or "ar"
    local objDir = util.join(ctx.build_dir, "cc_" .. mod)
    fs.mkdirs(objDir)

    local objs = _lazy_cc(ctx).compile {
        sources = srcs,
        includes = incDirs,
        flags = cflags,
        cxx = false,
        outdir = objDir,
        cwd = ctx.src,
        compiler = ccBin,
        exec = ctx.exec,
        record = ctx.record,
        log = ctx.log,
        tag = portName,
    }

    local outFile, soname
    if isShared then
        local base = "lib" .. libName .. "-" .. meta.pkg_release .. ".so"
        outFile = base .. "." .. meta.so_version
        soname = base .. "." .. meta.so_sover
        local rpathArgs = { "-Wl,-rpath,$ORIGIN" }
        for _, d in ipairs(allDeps) do
            rpathArgs[#rpathArgs + 1] = "-Wl,-rpath,$ORIGIN/../../" .. d.key .. "/lib"
        end
        if sslDep and sslDep.prefix then
            rpathArgs[#rpathArgs + 1] = "-Wl,-rpath,$ORIGIN/../../" .. util.basename(sslDep.prefix) .. "/lib"
        end
        local lcmd = util.concat({ ccBin, "-shared" }, _lazy_tc(ctx).linker_flags(), { "-Wl,-soname," .. soname, "-o", util.join(libDir, outFile) })
        for _, rp in ipairs(rpathArgs) do lcmd[#lcmd + 1] = rp end
        for _, o in ipairs(objs) do lcmd[#lcmd + 1] = o end
        for _, ld in ipairs(linkLibDirs) do lcmd[#lcmd + 1] = "-L" .. ld end
        for _, l in ipairs(linkLibs) do lcmd[#lcmd + 1] = "-l" .. l end
        ctx.exec(lcmd, { cwd = ctx.src, log = ctx.log })
        fs.symlink(outFile, util.join(libDir, soname))
        fs.symlink(soname, util.join(libDir, "lib" .. libName .. ".so"))
    else
        outFile = "lib" .. libName .. ".a"
        local arCmd = { arBin, "rcs", util.join(libDir, outFile) }
        for _, o in ipairs(objs) do arCmd[#arCmd + 1] = o end
        ctx.exec(arCmd, { cwd = ctx.src, log = ctx.log })
    end

    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "lib" .. libName,
        description = (ctx.description or ("libevent " .. mod)) .. " (gcpkg cc build)",
        version = meta.version,
        requires = pcReqs,
        libs = { libName },
        libs_private = pcLibsPriv,
        cflags = pcCflags,
    })

    local kind = isShared and "SHARED" or "STATIC"
    local soProp = soname and ('    IMPORTED_SONAME "' .. soname .. '"\n') or ""
    local linkProp = (#ifaceLinks > 0) and ('    INTERFACE_LINK_LIBRARIES "' .. table.concat(ifaceLinks, ";") .. '"\n') or ""
    fs.write(util.join(cmakeDir, "Libevent_" .. mod .. "Targets.cmake"),
        'get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n' ..
        'get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)\n\n' ..
        string.format([[
if(NOT TARGET libevent::%s)
  add_library(libevent::%s %s IMPORTED)
  set_target_properties(libevent::%s PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"
%s    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"
%s  )
endif()
]], mod, mod, kind, mod, outFile, soProp, linkProp))

    local cfgLines = {}
    for _, d in ipairs(directDeps) do
        cfgLines[#cfgLines + 1] = string.format(
            '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_LIBEVENT_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
            d.mod, d.pkg, d.key, d.pkg, cmake_escape(d.cfg_dir)
        )
    end
    if mod == "pthreads" then
        cfgLines[#cfgLines + 1] = "  if(NOT TARGET Threads::Threads)\n    find_dependency(Threads)\n  endif()"
    elseif mod == "openssl" and sslDep and sslDep.prefix then
        local sslKey = util.basename(sslDep.prefix)
        cfgLines[#cfgLines + 1] = string.format([[
  if(NOT TARGET OpenSSL::SSL)
    if(EXISTS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s")
      get_filename_component(_gcpkg_ssl_root "${CMAKE_CURRENT_LIST_DIR}/../../../../%s" ABSOLUTE)
      set(OPENSSL_ROOT_DIR "${_gcpkg_ssl_root}")
    endif()
    find_dependency(OpenSSL)
  endif()]], sslKey, sslKey)
    end

    fs.write(util.join(cmakeDir, "Libevent_" .. mod .. "Config.cmake"),
        "get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_LIBEVENT_" .. mod .. "_LOADED)\n" ..
        "if(NOT _gcpkg_loaded)\n" ..
        "  set_property(GLOBAL PROPERTY _GCPKG_LIBEVENT_" .. mod .. "_LOADED TRUE)\n" ..
        "  include(CMakeFindDependencyMacro)\n" ..
        table.concat(cfgLines, "\n") .. "\n" ..
        '  include("${CMAKE_CURRENT_LIST_DIR}/Libevent_' .. mod .. 'Targets.cmake")\n' ..
        "endif()\n")
    fs.write(util.join(cmakeDir, "Libevent_" .. mod .. "ConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], meta.version))

    return {
        includes = (mod == "core" or mod == "openssl") and { incDir } or {},
        libdirs = { libDir },
        libs = { libName },
        link_flags = (mod == "pthreads") and { "-lpthread" } or {},
        binaries = {},
    }
end

-- Atomic libevent subport factory (`core`, `extra`, `pthreads`, `openssl`).
-- All static metadata comes from each subport's sibling `features.yaml`.
function M.module_port(opts)
    local mod = assert(opts.mod, "libevent module_port requires mod")
    local libName = assert(opts.lib_name, "libevent module_port requires lib_name")

    local portDef = recipe.cmake {
        pre_build = function(ctx)
        fs = ctx.fs
            local portName = ctx.name
            local meta = read_upstream_meta(ctx, portName)
            local vars = build_config_vars(ctx, meta)
            if mod == "core" then
                patch_glibc_arc4random(ctx.src)
            end

            local directDeps = collect_ev_deps(ctx.dependencies)
            local allDeps = collect_ev_deps(ctx.all_dependencies)
            local sslDep = (mod == "openssl") and atomic.find_dep(ctx, "openssl") or nil

            -- Pre-generate headers into build dir via CMake configure_file or directly
            local depFindLines = {}
            local cfgDepLines = {}
            for _, d in ipairs(directDeps) do
                local dirEsc = cmake_escape(d.cfg_dir)
                depFindLines[#depFindLines + 1] = string.format(
                    'get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_LIBEVENT_%s_LOADED)\nif(NOT _dep_loaded)\n  find_package(%s CONFIG REQUIRED PATHS "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\nendif()',
                    d.mod, d.pkg, dirEsc
                )
                cfgDepLines[#cfgDepLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_LIBEVENT_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    d.mod, d.pkg, d.key, d.pkg, dirEsc
                )
            end

            local rpathEntries = { "$ORIGIN" }
            local appleRpathEntries = { "@loader_path" }
            for _, d in ipairs(allDeps) do
                rpathEntries[#rpathEntries + 1] = "$ORIGIN/../../" .. d.key .. "/lib"
                appleRpathEntries[#appleRpathEntries + 1] = "@loader_path/../../" .. d.key .. "/lib"
            end
            if sslDep and sslDep.prefix then
                local sslKey = util.basename(sslDep.prefix)
                rpathEntries[#rpathEntries + 1] = "$ORIGIN/../../" .. sslKey .. "/lib"
                appleRpathEntries[#appleRpathEntries + 1] = "@loader_path/../../" .. sslKey .. "/lib"
            end

            local srcsCM = {}
            local targetLinkCM = ""
            local extraFindCM = ""
            local headerInstallCM = 'install(DIRECTORY DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")'
            local buildIncCM = ""
            local pcReqLine = ""
            local pcPrivLine = ""
            local pcCflagsLine = ""

            -- Always generate evconfig-private.h inside src build prep (written to ctx.build_dir/include).
            local genInc = util.join(ctx.build_dir, "include")
            fs.mkdirs(util.join(genInc, "event2"))
            render_cmake_template(
                util.join(ctx.src, "evconfig-private.h.cmake"),
                util.join(genInc, "evconfig-private.h"),
                { _GNU_SOURCE = (ctx.os == "linux") }
            )

            if mod == "core" then
                render_cmake_template(
                    util.join(ctx.src, "event-config.h.cmake"),
                    util.join(genInc, "event2", "event-config.h"),
                    vars
                )
                for _, s in ipairs(core_sources_for_platform(meta, vars)) do
                    srcsCM[#srcsCM + 1] = '  "' .. s .. '"'
                end
                buildIncCM = string.format([=[
target_include_directories(%s
  PUBLIC $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
         $<BUILD_INTERFACE:%s>
         $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}"
          "${CMAKE_CURRENT_SOURCE_DIR}/compat"
)
]=], libName, cmake_escape(genInc))
                headerInstallCM = string.format([=[
file(GLOB _ev_compat_hdrs "${CMAKE_CURRENT_SOURCE_DIR}/include/*.h")
install(FILES ${_ev_compat_hdrs} DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")
file(GLOB _ev_pub_hdrs "${CMAKE_CURRENT_SOURCE_DIR}/include/event2/*.h")
list(FILTER _ev_pub_hdrs EXCLUDE REGEX "bufferevent_ssl\\.h$")
install(FILES ${_ev_pub_hdrs} "%s/event2/event-config.h" DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/event2")
]=], cmake_escape(genInc))
                pcCflagsLine = "Cflags: -I\\${includedir}"
            elseif mod == "extra" then
                local coreDep = atomic.find_dep(ctx, "libevent/core")
                assert(coreDep and coreDep.prefix, "gcpkg: libevent/extra: missing libevent/core")
                for _, s in ipairs(meta.src_extra) do
                    srcsCM[#srcsCM + 1] = '  "' .. s .. '"'
                end
                buildIncCM = string.format([=[
target_include_directories(%s
  PUBLIC $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  PRIVATE "%s"
          "%s"
          "${CMAKE_CURRENT_SOURCE_DIR}"
          "${CMAKE_CURRENT_SOURCE_DIR}/compat"
          "${CMAKE_CURRENT_SOURCE_DIR}/include"
)
]=], libName, cmake_escape(genInc), cmake_escape(util.join(coreDep.prefix, "include")))
                targetLinkCM = "target_link_libraries(event_extra PUBLIC libevent::core)"
                pcReqLine = "Requires: libevent_core\n"
            elseif mod == "pthreads" then
                local coreDep = atomic.find_dep(ctx, "libevent/core")
                assert(coreDep and coreDep.prefix, "gcpkg: libevent/pthreads: missing libevent/core")
                srcsCM = { '  "evthread_pthread.c"' }
                extraFindCM = "find_package(Threads REQUIRED)"
                cfgDepLines[#cfgDepLines + 1] = "  if(NOT TARGET Threads::Threads)\n    find_dependency(Threads)\n  endif()"
                buildIncCM = string.format([=[
target_include_directories(%s
  PUBLIC $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  PRIVATE "%s"
          "%s"
          "${CMAKE_CURRENT_SOURCE_DIR}"
          "${CMAKE_CURRENT_SOURCE_DIR}/compat"
          "${CMAKE_CURRENT_SOURCE_DIR}/include"
)
]=], libName, cmake_escape(genInc), cmake_escape(util.join(coreDep.prefix, "include")))
                targetLinkCM = "target_link_libraries(event_pthreads PUBLIC libevent::core Threads::Threads)"
                pcReqLine = "Requires: libevent_core\n"
                pcPrivLine = "Libs.private: -lpthread\n"
                pcCflagsLine = "Cflags: -pthread"
            elseif mod == "openssl" then
                local coreDep = atomic.find_dep(ctx, "libevent/core")
                assert(coreDep and coreDep.prefix, "gcpkg: libevent/openssl: missing libevent/core")
                assert(sslDep and sslDep.prefix, "gcpkg: libevent/openssl: missing openssl")
                local sslKey = util.basename(sslDep.prefix)
                local sslEsc = cmake_escape(sslDep.prefix)
                srcsCM = { '  "bufferevent_openssl.c"' }
                extraFindCM = string.format('set(OPENSSL_ROOT_DIR "%s")\nfind_package(OpenSSL REQUIRED)', sslEsc)
                cfgDepLines[#cfgDepLines + 1] = string.format([[
  if(NOT TARGET OpenSSL::SSL)
    if(EXISTS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s")
      get_filename_component(_gcpkg_ssl_root "${CMAKE_CURRENT_LIST_DIR}/../../../../%s" ABSOLUTE)
      set(OPENSSL_ROOT_DIR "${_gcpkg_ssl_root}")
    endif()
    find_dependency(OpenSSL)
  endif()]], sslKey, sslKey)
                buildIncCM = string.format([=[
target_include_directories(%s
  PUBLIC $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  PRIVATE "%s"
          "%s"
          "${CMAKE_CURRENT_SOURCE_DIR}"
          "${CMAKE_CURRENT_SOURCE_DIR}/compat"
          "${CMAKE_CURRENT_SOURCE_DIR}/include"
)
]=], libName, cmake_escape(genInc), cmake_escape(util.join(coreDep.prefix, "include")))
                targetLinkCM = "target_link_libraries(event_openssl PUBLIC libevent::core OpenSSL::SSL OpenSSL::Crypto)"
                headerInstallCM = 'install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/include/event2/bufferevent_ssl.h" DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/event2")'
                pcReqLine = "Requires: libevent_core openssl\n"
                pcCflagsLine = "Cflags: -I\\${includedir}"
            end

            local cm = string.format([=[
cmake_minimum_required(VERSION 3.16)
project(Libevent_%s LANGUAGES C VERSION %s)

include(CMakePackageConfigHelpers)
include(GNUInstallDirs)

set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "%s")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "%s")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

%s
%s

add_library(%s
%s
)
add_library(libevent::%s ALIAS %s)
set_target_properties(%s PROPERTIES EXPORT_NAME %s)
target_compile_definitions(%s PRIVATE HAVE_CONFIG_H)
if(UNIX)
  target_compile_definitions(%s PRIVATE _GNU_SOURCE=1)
endif()

if(BUILD_SHARED_LIBS)
  target_compile_definitions(%s PRIVATE %s_shared_EXPORTS)
  if(CMAKE_C_COMPILER_ID MATCHES "Clang|GNU")
    target_compile_options(%s PRIVATE -fvisibility=hidden)
  endif()
  if(UNIX AND NOT APPLE)
    set_target_properties(%s PROPERTIES
      OUTPUT_NAME "%s-%s"
      VERSION "%s"
      SOVERSION "%s"
    )
    add_custom_command(TARGET %s POST_BUILD
      COMMAND ${CMAKE_COMMAND} -E create_symlink
        "$<TARGET_SONAME_FILE_NAME:%s>"
        "${CMAKE_CURRENT_BINARY_DIR}/lib%s.so"
    )
    install(FILES "${CMAKE_CURRENT_BINARY_DIR}/lib%s.so"
      DESTINATION "${CMAKE_INSTALL_LIBDIR}"
    )
  else()
    set_target_properties(%s PROPERTIES
      OUTPUT_NAME "%s"
      VERSION "%s"
      SOVERSION "%s"
    )
  endif()
else()
  set_target_properties(%s PROPERTIES OUTPUT_NAME "%s")
endif()

%s
%s

install(TARGETS %s
  EXPORT Libevent_%sTargets
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)

%s

install(EXPORT Libevent_%sTargets
  NAMESPACE libevent::
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/Libevent_%s"
)

file(WRITE "${CMAKE_BINARY_DIR}/Libevent_%sConfig.cmake" [==[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_LIBEVENT_%s_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_LIBEVENT_%s_LOADED TRUE)
  include(CMakeFindDependencyMacro)
%s
  include("${CMAKE_CURRENT_LIST_DIR}/Libevent_%sTargets.cmake")
endif()
]==])
install(FILES "${CMAKE_BINARY_DIR}/Libevent_%sConfig.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/Libevent_%s"
)

write_basic_package_version_file(
  "${CMAKE_BINARY_DIR}/Libevent_%sConfigVersion.cmake"
  VERSION ${PROJECT_VERSION}
  COMPATIBILITY SameMajorVersion
)
install(FILES "${CMAKE_BINARY_DIR}/Libevent_%sConfigVersion.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/Libevent_%s"
)

file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/lib%s.pc" CONTENT
"prefix=\${pcfiledir}/../..\nexec_prefix=\${prefix}\nlibdir=\${prefix}/lib\nincludedir=\${prefix}/include\n\nName: lib%s\nDescription: %s\nURL: %s\nVersion: ${PROJECT_VERSION}\n%sLibs: -L\${libdir} -l%s\n%s%s\n")
install(FILES "${CMAKE_BINARY_DIR}/lib%s.pc"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/pkgconfig"
)
]=],
                mod, meta.version,
                table.concat(rpathEntries, ";"), table.concat(appleRpathEntries, ";"),
                table.concat(depFindLines, "\n"),
                extraFindCM,
                libName, table.concat(srcsCM, "\n"),
                mod, libName,
                libName, mod,
                libName,
                libName,
                libName, libName,
                libName,
                libName, libName, meta.pkg_release, meta.so_version, meta.so_sover,
                libName, libName, libName,
                libName,
                libName, libName, meta.so_version, meta.so_sover,
                libName, libName,
                buildIncCM,
                targetLinkCM,
                libName, mod,
                headerInstallCM,
                mod, mod,
                mod, mod, mod, table.concat(cfgDepLines, "\n"), mod,
                mod, mod,
                mod,
                mod, mod,
                libName, libName, ctx.description or ("libevent " .. mod), ctx.homepage or "", pcReqLine, libName, pcPrivLine, pcCflagsLine,
                libName
            )
            fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
        end,
        cmake = {
            generator = "Ninja",
            defines = {
                EVENT__DISABLE_TESTS = "ON",
                EVENT__DISABLE_SAMPLES = "ON",
                EVENT__DISABLE_BENCHMARK = "ON",
            },
        },
        exports = {
            includes = (mod == "core" or mod == "openssl") and { "@PREFIX@/include" } or {},
            libdirs = { "@LIBDIR@" },
            libs = { libName },
            link_flags = (mod == "pthreads") and { "-lpthread" } or {},
            binaries = {},
        },
    }

    local cmakeBuild = portDef.build
    portDef.resolve_inputs = M.resolve_inputs
    portDef.build = function(ctx)
        fs = ctx.fs
        fs = ctx.fs
        local on = ctx.features and ctx.features.enabled or {}
        local osCh = channels.selected_os_feature(on, ctx.ports)
        if osCh then
            return install_via_channel(ctx, mod, libName, osCh)
        end
        if on["vcpkg"] then
            return install_via_channel(ctx, mod, libName, "vcpkg")
        end
        if on["cc"] then
            return build_via_cc(ctx, opts)
        end
        return cmakeBuild(ctx)
    end
    return portDef
end

-- Zero-rebuild umbrella port: installs relocatable `LibeventConfig.cmake`
-- supporting `find_package(Libevent CONFIG REQUIRED [COMPONENTS ...])` and
-- `libevent::core` / `libevent::extra` / `libevent::pthreads` / `libevent::openssl`.
-- All static metadata comes from `ports/libevent/features.yaml`.
function M.umbrella_port()
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
        fs = ctx.fs
            local ver = assert(ctx.version, ctx.name .. ": missing version in features.yaml")
            local cmakeDir = util.join(ctx.prefix, "lib", "cmake", "libevent")
            fs.mkdirs(cmakeDir)

            local deps = collect_ev_deps(ctx.all_dependencies)
            local order = { core = 1, extra = 2, pthreads = 3, openssl = 4 }
            table.sort(deps, function(a, b)
                return (order[a.mod] or 99) < (order[b.mod] or 99)
            end)

            local findLines = {}
            local availMods = {}
            local libTargets = {}
            local pcReqs = {}
            local coreKey = nil
            for _, d in ipairs(deps) do
                availMods[#availMods + 1] = d.mod
                libTargets[#libTargets + 1] = "libevent::" .. d.mod
                if d.mod == "core" then coreKey = d.key end
                if d.mod == "core" or d.mod == "extra" then
                    pcReqs[#pcReqs + 1] = "libevent_" .. d.mod
                end
                findLines[#findLines + 1] = string.format(
                    '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_LIBEVENT_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                    d.mod, d.pkg, d.key, d.pkg, cmake_escape(d.cfg_dir)
                )
            end

            local coreIncLine = coreKey and string.format(
                'get_filename_component(LIBEVENT_INCLUDE_DIRS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/include" ABSOLUTE)\nset(LIBEVENT_INCLUDE_DIR "${LIBEVENT_INCLUDE_DIRS}")',
                coreKey
            ) or ""

            fs.write(util.join(cmakeDir, "LibeventConfig.cmake"), string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_LIBEVENT_UMBRELLA_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_LIBEVENT_UMBRELLA_LOADED TRUE)
  include(CMakeFindDependencyMacro)
%s
endif()
set(LIBEVENT_VERSION "%s")
set(LIBEVENT_FOUND TRUE)
set(Libevent_FOUND TRUE)
%s
set(_gcpkg_ev_avail "%s")
set(LIBEVENT_LIBRARIES "")
if(Libevent_FIND_COMPONENTS)
  foreach(_c IN LISTS Libevent_FIND_COMPONENTS)
    list(FIND _gcpkg_ev_avail "${_c}" _idx)
    if(_idx EQUAL -1)
      if(Libevent_FIND_REQUIRED_${_c})
        message(FATAL_ERROR "Libevent component '${_c}' is not installed in this gcpkg store")
      endif()
    else()
      set(Libevent_${_c}_FOUND TRUE)
      set(LIBEVENT_${_c}_FOUND TRUE)
      list(APPEND LIBEVENT_LIBRARIES "libevent::${_c}")
    endif()
  endforeach()
else()
  foreach(_c IN LISTS _gcpkg_ev_avail)
    set(Libevent_${_c}_FOUND TRUE)
    set(LIBEVENT_${_c}_FOUND TRUE)
    list(APPEND LIBEVENT_LIBRARIES "libevent::${_c}")
  endforeach()
endif()
set(LIBEVENT_LIBRARY "${LIBEVENT_LIBRARIES}")
]], table.concat(findLines, "\n"), ver, coreIncLine, table.concat(availMods, ";")))

            fs.write(util.join(cmakeDir, "LibeventConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
]], ver))

            atomic.write_pkgconfig({
                prefix = ctx.prefix,
                name = "libevent",
                description = "libevent umbrella pkg-config (core + extra)",
                version = ver,
                requires = pcReqs,
            })

            return {
                includes = {},
                libdirs = {},
                libs = {},
                binaries = {},
            }
        end,
        exports = {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = {},
        },
    }
end

function M.resolve_inputs(ctx)
    if ctx.has and ctx.has("plugins/recipe") then
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end
end

return M
