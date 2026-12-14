-- sdl3 3.4.20 -- gcpkg port definition.
-- Static SDL3 with source-built Wayland/ALSA/udev/dbus; X11/EGL/Vulkan and other host SDKs off.
-- License files are installed under share/doc/sdl3 by gcpkg.port_helpers.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local helpers = ctx.use("plugins/recipe").helpers
        local fs = ctx.fs
        local _spec = (function()
return recipe.cmake {
    pre_build = function(ctx)
        helpers.restrict_pkgconfig(ctx)
        local checks = util.join(ctx.src, "cmake", "sdlchecks.cmake")
        assert(fs.isfile(checks), "SDL3 sdlchecks.cmake is missing")
        local text = fs.read(checks)
        local old = 'set(WAYLAND_PKG_CONFIG_SPEC "wayland-client>=1.18" wayland-egl wayland-cursor egl "xkbcommon>=0.5.0")'
        local new = 'set(WAYLAND_PKG_CONFIG_SPEC "wayland-client>=1.18" wayland-egl wayland-cursor "xkbcommon>=0.5.0")'
        local start, finish = text:find(old, 1, true)
        if start then
            fs.write(checks, text:sub(1, start - 1) .. new .. text:sub(finish + 1))
        else
            assert(text:find(new, 1, true), "SDL3 Wayland pkg-config spec is neither upstream nor source-only")
        end
    end,
    cmake = {
        generator = "Ninja",
        defines = function(ctx)
            local hasAlsa = ctx.dep("alsa-lib") ~= nil
            local hasDbus = ctx.dep("dbus") ~= nil
            local alsa = hasAlsa and helpers.lib_file(ctx, "alsa-lib", "asound") or nil
            local dbusFlags = hasDbus and helpers.dep_include_flags(ctx, "dbus") or ""
            local dbusDirs = hasDbus and helpers.dep_include_dirs(ctx, "dbus") or ""
            local linkage = ctx.linkage and ctx.linkage() or "static"
            local sharedOn = (linkage == "shared" or linkage == "both") and "ON" or "OFF"
            local staticOn = (linkage ~= "shared") and "ON" or "OFF"
            return {
                CMAKE_BUILD_TYPE = "Release",
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_C_FLAGS = dbusFlags,
                CMAKE_CXX_FLAGS = dbusFlags,
                CMAKE_REQUIRED_INCLUDES = dbusDirs,
                CMAKE_PREFIX_PATH = helpers.cmake_prefix(ctx),
                CMAKE_LIBRARY_PATH = helpers.direct_path_list(ctx, "libdirs"),
                CMAKE_INCLUDE_PATH = helpers.direct_path_list(ctx, "includes"),
                ALSA_INCLUDE_DIR = hasAlsa and helpers.dep_include(ctx, "alsa-lib") or "",
                ALSA_INCLUDE_DIRS = hasAlsa and helpers.dep_include(ctx, "alsa-lib") or "",
                ALSA_LIBRARY = alsa or "",
                ALSA_LIBRARIES = alsa or "",
                BUILD_SHARED_LIBS = sharedOn,
                -- Source-only Linux/clang results supplied explicitly so the
                -- CMake check_* macros never spawn try_compile test projects.
                HAVE_SDL_THREADS = "TRUE",
                HAVE_SDL_TIMERS = "TRUE",
                HAVE_PTHREADS = "TRUE",
                HAVE_RECURSIVE_MUTEXES = "TRUE",
                HAVE_PTHREADS_SEM = "TRUE",
                SDL_CPU_X64 = "1",
                LIBC_IS_GLIBC = "TRUE",
                HAVE_WL_VERSION_SCRIPT = "TRUE",
                COMPILER_SUPPORTS_GCC_ATOMICS = "TRUE",
                HAVE_LIBUDEV_H = "TRUE",
                HAVE_ALLOCA_H = "TRUE",
                HAVE_FLOAT_H = "TRUE",
                HAVE_STDARG_H = "TRUE",
                HAVE_STDDEF_H = "TRUE",
                HAVE_STDINT_H = "TRUE",
                HAVE_INTTYPES_H = "TRUE",
                HAVE_LIMITS_H = "TRUE",
                HAVE_MALLOC_H = "TRUE",
                HAVE_MATH_H = "TRUE",
                HAVE_MEMORY_H = "TRUE",
                HAVE_SIGNAL_H = "TRUE",
                HAVE_STDIO_H = "TRUE",
                HAVE_STDLIB_H = "TRUE",
                HAVE_STRINGS_H = "TRUE",
                HAVE_STRING_H = "TRUE",
                HAVE_SYS_TYPES_H = "TRUE",
                HAVE_WCHAR_H = "TRUE",
                HAVE_ICONV_H = "TRUE",
                HAVE_LIBC = "TRUE",
                HAVE_DBUS_DBUS_H = "TRUE",
                HAVE_LIBDECOR_H = "TRUE",
                HAVE_LINUX_INPUT_H = "TRUE",
                HAVE_DLOPEN = "TRUE",
                HAVE_ABS = "TRUE",
                HAVE_ACOS = "TRUE",
                HAVE_ACOSF = "TRUE",
                HAVE_ASIN = "TRUE",
                HAVE_ASINF = "TRUE",
                HAVE_ATAN = "TRUE",
                HAVE_ATAN2 = "TRUE",
                HAVE_ATAN2F = "TRUE",
                HAVE_ATANF = "TRUE",
                HAVE_ATOF = "TRUE",
                HAVE_ATOI = "TRUE",
                HAVE_CEIL = "TRUE",
                HAVE_CEILF = "TRUE",
                HAVE_CLOCK_GETTIME = "TRUE",
                HAVE_COPYSIGN = "TRUE",
                HAVE_COPYSIGNF = "TRUE",
                HAVE_COS = "TRUE",
                HAVE_COSF = "TRUE",
                HAVE_EXP = "TRUE",
                HAVE_EXPF = "TRUE",
                HAVE_FABS = "TRUE",
                HAVE_FABSF = "TRUE",
                HAVE_FDATASYNC = "TRUE",
                HAVE_FLOOR = "TRUE",
                HAVE_FLOORF = "TRUE",
                HAVE_FMOD = "TRUE",
                HAVE_FMODF = "TRUE",
                HAVE_FSEEKO = "TRUE",
                HAVE_GETENV = "TRUE",
                HAVE_GETHOSTNAME = "TRUE",
                HAVE_GETPAGESIZE = "TRUE",
                HAVE_GMTIME_R = "TRUE",
                HAVE_ISINF = "TRUE",
                HAVE_ISNAN = "TRUE",
                HAVE_LOCALTIME_R = "TRUE",
                HAVE_LOG = "TRUE",
                HAVE_LOG10 = "TRUE",
                HAVE_LOGF = "TRUE",
                HAVE_LROUND = "TRUE",
                HAVE_LROUNDF = "TRUE",
                HAVE_MALLOC = "TRUE",
                HAVE_MEMCMP = "TRUE",
                HAVE_MEMCPY = "TRUE",
                HAVE_MEMMOVE = "TRUE",
                HAVE_MEMSET = "TRUE",
                HAVE_MODF = "TRUE",
                HAVE_MODFF = "TRUE",
                HAVE_NANOSLEEP = "TRUE",
                HAVE_POW = "TRUE",
                HAVE_POWF = "TRUE",
                HAVE_PPOLL = "TRUE",
                HAVE_PUTENV = "TRUE",
                HAVE_ROUND = "TRUE",
                HAVE_ROUNDF = "TRUE",
                HAVE_SCALBN = "TRUE",
                HAVE_SCALBNF = "TRUE",
                HAVE_SETENV = "TRUE",
                HAVE_SETJMP = "TRUE",
                HAVE_SIGACTION = "TRUE",
                HAVE_SIN = "TRUE",
                HAVE_SINF = "TRUE",
                HAVE_SQRT = "TRUE",
                HAVE_SQRTF = "TRUE",
                HAVE_STRCHR = "TRUE",
                HAVE_STRCMP = "TRUE",
                HAVE_STRLEN = "TRUE",
                HAVE_STRNCMP = "TRUE",
                HAVE_STRNLEN = "TRUE",
                HAVE_STRPBRK = "TRUE",
                HAVE_STRRCHR = "TRUE",
                HAVE_STRSTR = "TRUE",
                HAVE_STRTOD = "TRUE",
                HAVE_STRTOK_R = "TRUE",
                HAVE_STRTOL = "TRUE",
                HAVE_STRTOLL = "TRUE",
                HAVE_STRTOUL = "TRUE",
                HAVE_STRTOULL = "TRUE",
                HAVE_SYSCONF = "TRUE",
                HAVE_TAN = "TRUE",
                HAVE_TANF = "TRUE",
                HAVE_TRUNC = "TRUE",
                HAVE_TRUNCF = "TRUE",
                HAVE_UNSETENV = "TRUE",
                HAVE_VSNPRINTF = "TRUE",
                HAVE_VSSCANF = "TRUE",
                HAVE_GCC_ATOMICS = "TRUE",
                HAVE_GCC_SYNC_LOCK_TEST_AND_SET = "TRUE",
                HAVE_SIGTIMEDWAIT = "TRUE",
                HAVE_GETRESGID = "TRUE",
                HAVE_GETRESUID = "TRUE",
                HAVE_NL_LANGINFO = "TRUE",
                HAVE_MEMFD_CREATE = "TRUE",
                HAVE_POSIX_FALLOCATE = "TRUE",
                HAVE_POSIX_SPAWN_FILE_ACTIONS_ADDCHDIR = "TRUE",
                HAVE_STRCASESTR = "TRUE",
                HAVE_FOPEN64 = "TRUE",
                HAVE_FSEEKO64 = "TRUE",
                HAVE_SSCANF = "TRUE",
                HAVE__EXIT = "TRUE",
                HAVE_STRLCAT = "TRUE",
                HAVE_STRLCPY = "TRUE",
                HAVE_WCSCMP = "TRUE",
                HAVE_WCSDUP = "TRUE",
                HAVE_WCSLCAT = "TRUE",
                HAVE_WCSLCPY = "TRUE",
                HAVE_WCSLEN = "TRUE",
                HAVE_WCSNCMP = "TRUE",
                HAVE_WCSNLEN = "TRUE",
                HAVE_WCSSTR = "TRUE",
                HAVE_WCSTOL = "TRUE",
                HAVE_BCOPY = "TRUE",
                HAVE_INDEX = "TRUE",
                HAVE_RINDEX = "TRUE",
                SDL_SHARED = sharedOn, SDL_STATIC = staticOn,
                SDL_ALSA = hasAlsa and "ON" or "OFF",
                SDL_WAYLAND = ctx.dep("wayland") and "ON" or "OFF",
                SDL_WAYLAND_LIBDECOR = ctx.dep("libdecor") and "ON" or "OFF",
                SDL_LIBUDEV = ctx.dep("eudev") and "ON" or "OFF",
                SDL_DBUS = hasDbus and "ON" or "OFF",
                SDL_IBUS = hasDbus and "ON" or "OFF",
            }
        end,
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/SDL3" },
        libdirs = { "@LIBDIR@" },
        libs = { "SDL3" },
        binaries = {},
        link_flags = { "-lasound", "-ludev", "-ldbus-1", "-ldecor-0", "-ldl",
                       "-lwayland-client", "-lwayland-cursor", "-lwayland-egl",
                       "-lxkbcommon", "-lpthread", "-lm", "-lstdc++" },
    },
    post_install = function(ctx) helpers.license(ctx, { "LICENSE.txt" }) end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
