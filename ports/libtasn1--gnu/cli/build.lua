-- libtasn1-cli 4.20.0 -- atomic GNU ASN.1 CLI tools (asn1Parser, asn1Coding, asn1Decoding) linking libtasn1.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libtasn1--gnu/cli",
    version = "4.20.0",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/libtasn1/",
    description = "Atomic GNU libtasn1 CLI tools (asn1Parser, asn1Coding, asn1Decoding) linking libtasn1",
    source = {
        url = "https://ftp.gnu.org/gnu/libtasn1/libtasn1-4.20.0.tar.gz",
        sha256 = "92e0e3bd4c02d4aeee76036b2ddd83f0c732ba4cda5cb71d583272b23587a76c",
        strip = 1,
    },
    dependencies = { "libtasn1--gnu" },
    build = function(ctx)
        local dep = assert(ctx.dep("libtasn1"), "gcpkg: libtasn1-cli requires libtasn1")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        local cfgdir = util.join(ctx.src, "_gcpkg_cfg")
        fs.mkdirs(bindir)
        fs.mkdirs(cfgdir)
        fs.write(util.join(cfgdir, "config.h"), [[
#define PACKAGE "libtasn1"
#define PACKAGE_NAME "GNU Libtasn1"
#define PACKAGE_BUGREPORT "help-libtasn1@gnu.org"
#define PACKAGE_URL "https://www.gnu.org/software/libtasn1/"
#define VERSION "4.20.0"
#define _GL_ATTRIBUTE_PURE
#define _GL_ATTRIBUTE_CONST
#define _GL_ATTRIBUTE_NONNULL(x)
#define _GL_ATTRIBUTE_MALLOC
#define _GL_ATTRIBUTE_DEALLOC_FREE
#define _GL_ATTRIBUTE_RETURNS_NONNULL
#define _GL_ATTRIBUTE_SENTINEL
#define _GL_INLINE static inline
#define _GL_INLINE_HEADER_BEGIN
#define _GL_INLINE_HEADER_END
#define _GL_EXTERN_C
#define _GL_UNUSED
#define _GL_CONFIG_H_INCLUDED 1
#define HAVE_CLOCK_GETTIME 1
#define HAVE_GETTIMEOFDAY 1
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
]])
        fs.write(util.join(cfgdir, "idx.h"), "#include <stddef.h>\ntypedef ptrdiff_t idx_t;\n")
        fs.write(util.join(cfgdir, "gettext.h"), "#define _(s) (s)\n#define gettext(s) (s)\n")
        fs.write(util.join(cfgdir, "progname.h"), "extern const char *program_name;\nvoid set_program_name(const char *argv0);\n")
        fs.write(util.join(cfgdir, "version-etc.h"), "extern const char version_etc_copyright[];\nvoid version_etc(FILE *stream, const char *command_name, const char *package, const char *version, ...);\nvoid emit_bug_reporting_address(void);\n")
        fs.write(util.join(cfgdir, "read-file.h"), "#include <stddef.h>\n#define RF_BINARY 1\nchar *read_file(const char *filename, int flags, size_t *length);\n")
        fs.write(util.join(cfgdir, "timespec.h"), "#include <time.h>\nstatic inline void gettime(struct timespec *ts) { clock_gettime(CLOCK_REALTIME, ts); }\n")
        fs.write(util.join(cfgdir, "helpers.c"), [[
#include <stdio.h>
#include <stdlib.h>
#include <stdarg.h>
#include <string.h>
const char *program_name = "libtasn1";
const char version_etc_copyright[] = "Copyright (C) Free Software Foundation, Inc.";
void set_program_name(const char *argv0) { program_name = argv0 ? argv0 : "libtasn1"; }
void version_etc(FILE *stream, const char *cmd, const char *pkg, const char *ver, ...) {
    fprintf(stream, "%s (%s) %s\n%s\n", cmd ? cmd : pkg, pkg, ver, version_etc_copyright);
}
void emit_bug_reporting_address(void) {
    printf("Report bugs to: %s\n", "help-libtasn1@gnu.org");
}
char *read_file(const char *filename, int flags, size_t *length) {
    (void)flags;
    FILE *f = fopen(filename, "rb");
    if (!f) return NULL;
    if (fseek(f, 0, SEEK_END) != 0) { fclose(f); return NULL; }
    long sz = ftell(f);
    if (sz < 0) { fclose(f); return NULL; }
    rewind(f);
    char *buf = (char *)malloc((size_t)sz + 1);
    if (!buf) { fclose(f); return NULL; }
    size_t n = fread(buf, 1, (size_t)sz, f);
    buf[n] = '\0';
    fclose(f);
    if (length) *length = n;
    return buf;
}
]])
        local inc = util.join(dep.prefix, "include")
        local libdir = util.join(dep.prefix, "lib")
        local srcdir = util.join(ctx.src, "src")
        local helper = util.join(cfgdir, "helpers.c")
        for _, pair in ipairs({
            { "asn1Parser",   { util.join(srcdir, "asn1Parser.c"), helper } },
            { "asn1Coding",   { util.join(srcdir, "asn1Coding.c"), helper } },
            { "asn1Decoding", { util.join(srcdir, "asn1Decoding.c"), util.join(srcdir, "benchmark.c"), helper } },
        }) do
            local cmd = { cc, "-O2", "-D_GNU_SOURCE", "-I" .. cfgdir, "-I" .. srcdir, "-I" .. inc }
            for _, s in ipairs(pair[2]) do cmd[#cmd + 1] = s end
            cmd[#cmd + 1] = "-L" .. libdir
            cmd[#cmd + 1] = "-Wl,-rpath," .. libdir
            cmd[#cmd + 1] = "-ltasn1"
            cmd[#cmd + 1] = "-o"
            cmd[#cmd + 1] = util.join(bindir, pair[1])
            ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
