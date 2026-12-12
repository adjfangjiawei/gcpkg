-- Pure build procedure for pkgconf/cli (all static metadata in features.yaml).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local dep = assert(ctx.dep("libpkgconf"), "gcpkg: pkgconf/cli requires pkgconf/libpkgconf")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        local cfgdir = util.join(ctx.src, "_gcpkg_cfg", "libpkgconf")
        fs.mkdirs(bindir)
        fs.mkdirs(cfgdir)
        fs.write(util.join(cfgdir, "config.h"), string.format([[
#define PACKAGE_NAME "pkgconf"
#define PACKAGE_VERSION "%s"
#define PACKAGE_BUGREPORT "https://todo.sr.ht/~kaniini/pkgconf"
#define SYSTEM_LIBDIR "%s/lib"
#define SYSTEM_INCLUDEDIR "%s/include"
#define PKG_DEFAULT_PATH "%s/lib/pkgconfig:%s/share/pkgconfig"
#define PERSONALITY_PATH "%s/lib/pkgconfig/personality.d:%s/share/pkgconfig/personality.d"
#define HAVE_STRLCAT 1
#define HAVE_STRLCPY 1
#define HAVE_STRNDUP 1
#define HAVE_STRDUP 1
#define HAVE_STRNCASECMP 1
#define HAVE_STRCASECMP 1
]], ctx.version, ctx.prefix, ctx.prefix, ctx.prefix, ctx.prefix, ctx.prefix, ctx.prefix))
        local depKey = util.basename(dep.prefix)
        local libdir = util.join(dep.prefix, "lib")
        local inc = util.join(dep.prefix, "include", "pkgconf")
        local clidir = util.join(ctx.src, "cli")
        ctx.exec({
            cc, "-std=c99", "-O2", "-D_DEFAULT_SOURCE", "-DPKGCONFIG_IS_STATIC",
            "-I" .. util.join(ctx.src, "_gcpkg_cfg"),
            "-I" .. inc,
            "-I" .. ctx.src,
            util.join(clidir, "main.c"),
            util.join(clidir, "getopt_long.c"),
            util.join(clidir, "renderer-msvc.c"),
            "-L" .. libdir,
            "-Wl,-rpath,$ORIGIN/../lib",
            "-Wl,-rpath,$ORIGIN/../../" .. depKey .. "/lib",
            "-lpkgconf",
            "-o", util.join(bindir, "pkgconf"),
        }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ "ln", "-sf", "pkgconf", util.join(bindir, "pkg-config") }, { log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
