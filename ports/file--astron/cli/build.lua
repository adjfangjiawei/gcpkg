-- file-cli 5.46 -- atomic file(1) CLI utility linked against installed libmagic.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "file--astron/cli",
    version = "5.46",
    license = "BSD-2-Clause",
    homepage = "https://www.darwinsys.com/file/",
    description = "Atomic file(1) command-line utility linked against libmagic",
    source = {
        url = "https://astron.com/pub/file/file-5.46.tar.gz",
        sha256 = "c9cc77c7c560c543135edc555af609d5619dbef011997e988ce40a3d75d86088",
        strip = 1,
    },
    dependencies = { "file--astron/libmagic" },
    build = function(ctx)
        local libmagic = assert(ctx.dep("libmagic"), "gcpkg: file-cli requires libmagic")
        local inc = util.join(libmagic.prefix, "include")
        local libdir = util.join(libmagic.prefix, "lib")
        local magicPath = util.join(libmagic.prefix, "share", "misc", "magic")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        -- Minimal config.h for standalone file.c build against installed libmagic.
        local cfgDir = util.join(ctx.src, "_gcpkg_cfg")
        fs.mkdirs(cfgDir)
        fs.write(util.join(cfgDir, "config.h"), [[
#define _GNU_SOURCE 1
#define VERSION "5.46"
#define HAVE_UNISTD_H 1
#define HAVE_STDINT_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_FCNTL_H 1
#define HAVE_GETOPT_H 1
#define HAVE_GETOPT_LONG 1
#define HAVE_LOCALE_H 1
#define HAVE_WCHAR_H 1
#define HAVE_WCTYPE_H 1
#define HAVE_MBRTOWC 1
#define HAVE_WCWIDTH 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_PARAM_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_LIMITS_H 1
#define HAVE_ERR_H 1
#define HAVE_STRERROR 1
#define HAVE_STRNDUP 1
#define HAVE_STRTOF 1
#define HAVE_PIPE 1
#define HAVE_FORK 1
#define HAVE_REALPATH 1
#define HAVE_POSIX_SPAWNP 1
#define HAVE_STDDEF_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRING_H 1
#define HAVE_TIME_H 1
#define HAVE_SYS_TIME_H 1
#define HAVE_CTYPE_H 1
]])
        local out = util.join(bindir, "file")
        ctx.exec({
            cc, "-O2",
            "-DHAVE_CONFIG_H",
            '-DMAGIC="' .. magicPath .. '"',
            "-I" .. cfgDir,
            "-I" .. inc,
            "-I" .. util.join(ctx.src, "src"),
            util.join(ctx.src, "src", "file.c"),
            util.join(ctx.src, "src", "seccomp.c"),
            "-L" .. libdir,
            "-Wl,-rpath," .. libdir,
            "-lmagic", "-lm",
            "-o", out,
        }, { cwd = ctx.src, log = ctx.log })
        return {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = { bindir },
        }
    end,
}
